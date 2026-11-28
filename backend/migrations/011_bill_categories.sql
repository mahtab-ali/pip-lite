-- 011_bill_categories.sql
-- Bills get a category (rent, utilities, groceries or other; default other),
-- and the monthly summary gets per-category totals.
--
-- Follows the decisions already made:
--   * Same shape as bills.split_method (001): not-null text with a default and
--     a check list, not a Postgres enum, so a later category is one
--     constraint change.
--   * Not null with a constant default: existing bills become 'other', existing
--     clients that don't send a category keep working, and on Postgres 11+
--     adding the column does not rewrite the table.
--   * Like the note (006), a category is a label and not money, so access needs
--     no new grant or policy:
--       - authenticated already has table-level select/insert/update on
--         public.bills (001), which covers new columns.
--       - Members of the household can read it (bills_select_member,
--         backend/migrations/002_household_bills_policies.sql:55). The bill's
--         creator sets it when adding the bill (bills_insert_member_as_creator,
--         002:59). The bill's creator or the household's creator, while still
--         a member, can change it (bills_update_creator,
--         backend/migrations/010_household_creator_manages_bills.sql:58).
--       - The 008 guard triggers freeze only amount and payer on bills that
--         involve a former member, so a category stays editable, like a note.
--   * The totals use the monthly summary's rules (007): money is bigint
--     *_cents, sums are cast back to bigint, the month is any date in it,
--     truncated to a UTC calendar month [first day, first day of next month),
--     and a bill counts in the month of bills.created_at.
--   * Security invoker, so the caller's RLS applies, and a non-member gets no
--     rows (the is_household_member() filter below, so the four zero rows are
--     not shown to them either).
--   * Execute is revoked from public and granted to authenticated only.
--
-- Choices made here:
--   * The per-member summary, household_monthly_summary() (007), stays as it
--     is. Category totals are household totals, a different grain from its
--     one row per member, so they come from a companion function with the same
--     arguments: household_monthly_category_totals(p_household_id, p_month).
--     Adding up total_cents over categories gives the sum of bills_paid_cents
--     in household_monthly_summary() for the same month.
--   * Every category gets a row, with zeros for a category with no bills that
--     month, as every member gets a row in 007. Rows come in a fixed order:
--     rent, utilities, groceries, other. The list matches bills_category_check;
--     change both together.

alter table public.bills
  add column category text not null default 'other'
  constraint bills_category_check
    check (category in ('rent', 'utilities', 'groceries', 'other'));

create function public.household_monthly_category_totals(p_household_id uuid, p_month date)
returns table (
  category    text,
  bills_count bigint,
  total_cents bigint
)
language sql
stable
security invoker
set search_path = public, pg_temp
as $$
  with bounds as (
    select
      (date_trunc('month', p_month::timestamp) at time zone 'UTC')                      as month_start,
      ((date_trunc('month', p_month::timestamp) + interval '1 month') at time zone 'UTC') as month_end
  ),
  categories (category, sort_order) as (
    values ('rent', 1), ('utilities', 2), ('groceries', 3), ('other', 4)
  ),
  month_bills as (
    select b.category, b.amount_cents
    from public.bills b
    cross join bounds
    where b.household_id = p_household_id
      and b.created_at >= bounds.month_start
      and b.created_at <  bounds.month_end
  )
  select
    c.category,
    count(mb.amount_cents)::bigint              as bills_count,
    coalesce(sum(mb.amount_cents), 0)::bigint   as total_cents
  from categories c
  left join month_bills mb on mb.category = c.category
  where public.is_household_member(p_household_id)
  group by c.category, c.sort_order
  order by c.sort_order;
$$;

-- ---------------------------------------------------------------------------
-- Grants: signed-in users only; anonymous visitors get nothing.
-- ---------------------------------------------------------------------------

revoke all on function public.household_monthly_category_totals(uuid, date) from public;
grant execute on function public.household_monthly_category_totals(uuid, date) to authenticated;
