-- 010_bill_category.sql
-- Bills get a category (rent, utilities, groceries or other; default other),
-- and the monthly summary gets per-category totals.
--
-- Follows the decisions already made:
--   * Same shape as split_method (001): text with a fixed list in a check
--     constraint, not null with a default. Adding a column with a constant
--     default does not rewrite the table; every existing bill becomes 'other'.
--   * Access needs no new grant or policy:
--       - authenticated already has table-level select/insert/update on
--         public.bills (001), which covers new columns.
--       - Current members can read it (bills_select_member,
--         backend/migrations/002_household_bills_policies.sql:55).
--       - It is set when adding a bill as yourself
--         (bills_insert_member_as_creator, 002:59) and changed by the bill's
--         author or the household creator
--         (bills_update_creator_or_household_creator,
--         backend/migrations/009_household_creator_edits_bills.sql:49).
--       - bills_guard_update (001) keeps updated_at current, and the 008
--         guard triggers still freeze bills involving a departed member, so
--         their category cannot change either.
--   * household_monthly_summary() keeps its signature (as in 008). The
--     category totals come from a companion function with the same month
--     rules: a bill counts in the month of bills.created_at, UTC calendar
--     months, security invoker so the caller's RLS applies, signed-in users
--     only.
--   * Money is bigint cents. For any month, the category totals add up to the
--     sum of bills_paid_cents in household_monthly_summary(), so the two
--     views never disagree.

-- ---------------------------------------------------------------------------
-- Column
-- ---------------------------------------------------------------------------

alter table public.bills
  add column category text not null default 'other'
  constraint bills_category_valid
    check (category in ('rent', 'utilities', 'groceries', 'other'));

-- ---------------------------------------------------------------------------
-- Per-category totals for one household and one calendar month
--
-- One row per category, always all four and in a fixed order (rent,
-- utilities, groceries, other), with zeros for a category that had no bills,
-- so the app can render a stable list, as the member summary does.
-- A caller who is not a current member gets no rows.
-- p_month can be any day in the month; it is truncated to the 1st.
-- ---------------------------------------------------------------------------

create function public.household_monthly_category_totals(p_household_id uuid, p_month date)
returns table (
  category    text,
  bill_count  bigint,
  total_cents bigint
)
language sql
stable
strict
security invoker
set search_path = public, pg_temp
as $$
  with bounds as (
    select
      (date_trunc('month', p_month::timestamp) at time zone 'UTC')                       as month_start,
      ((date_trunc('month', p_month::timestamp) + interval '1 month') at time zone 'UTC') as month_end
  ),
  categories (category, sort_order) as (
    values ('rent', 1), ('utilities', 2), ('groceries', 3), ('other', 4)
  )
  select
    c.category,
    count(b.id)::bigint                       as bill_count,
    coalesce(sum(b.amount_cents), 0)::bigint  as total_cents
  from categories c
  cross join bounds
  left join public.bills b
    on  b.household_id = p_household_id
    and b.category     = c.category
    and b.created_at  >= bounds.month_start
    and b.created_at  <  bounds.month_end
  where public.is_household_member(p_household_id)
  group by c.category, c.sort_order
  order by c.sort_order;
$$;

-- ---------------------------------------------------------------------------
-- Grants: signed-in users only; anonymous visitors get nothing.
-- ---------------------------------------------------------------------------

revoke all on function public.household_monthly_category_totals(uuid, date) from public;
grant execute on function public.household_monthly_category_totals(uuid, date) to authenticated;
