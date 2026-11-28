-- 007_household_monthly_summary.sql
-- Monthly summary: for one household and one calendar month, one row per
-- member with what they paid for bills, their share of bills, what they paid
-- and received in settlements, and their net balance for that month.
--
-- Follows the decisions already made:
--   * Money is bigint minor units (cents); every column is an exact sum.
--   * Same formula and sign as household_balances() (004):
--       net = bills paid - shares owed + settlements paid - settlements received
--     Positive means the household owes this member for the month, negative
--     means they owe; the nets in a household sum to zero. Adding up every
--     month's net for a member gives their household_balances() figure.
--   * Security invoker, so the caller's RLS applies: a non-member sees no
--     members, bills or settlements and gets no rows. No new grant or policy.
--   * Signed-in users only; anonymous visitors cannot execute it.
--
-- Which month a record belongs to:
--   * Bills have no separate bill date, so a bill counts in the month of its
--     created_at, and its shares count in the same month as the bill.
--   * Settlements count in the month of their created_at.
--   * Months run on UTC calendar boundaries, so every member and device sees
--     the same totals.
--
-- p_month can be any day in the month (the app can pass the 1st); it is
-- truncated to the first of the month. Every current member gets a row, with
-- zeros if they had nothing that month. Members cannot leave while they have
-- bills, shares or settlements, so no activity is lost to a departed member.

create function public.household_monthly_summary(p_household_id uuid, p_month date)
returns table (
  user_id                    uuid,
  bills_paid_cents           bigint,
  share_cents                bigint,
  settlements_paid_cents     bigint,
  settlements_received_cents bigint,
  net_cents                  bigint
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
  totals as (
    select
      m.user_id,
      m.joined_at,
      coalesce((select sum(b.amount_cents) from public.bills b
                where b.household_id = m.household_id and b.paid_by = m.user_id
                  and b.created_at >= bounds.month_start and b.created_at < bounds.month_end), 0)::bigint
        as bills_paid_cents,
      coalesce((select sum(s.amount_cents) from public.bill_shares s
                join public.bills b on b.id = s.bill_id
                where s.household_id = m.household_id and s.user_id = m.user_id
                  and b.created_at >= bounds.month_start and b.created_at < bounds.month_end), 0)::bigint
        as share_cents,
      coalesce((select sum(x.amount_cents) from public.settlements x
                where x.household_id = m.household_id and x.paid_by = m.user_id
                  and x.created_at >= bounds.month_start and x.created_at < bounds.month_end), 0)::bigint
        as settlements_paid_cents,
      coalesce((select sum(x.amount_cents) from public.settlements x
                where x.household_id = m.household_id and x.paid_to = m.user_id
                  and x.created_at >= bounds.month_start and x.created_at < bounds.month_end), 0)::bigint
        as settlements_received_cents
    from public.household_members m
    cross join bounds
    where m.household_id = p_household_id
  )
  select
    t.user_id,
    t.bills_paid_cents,
    t.share_cents,
    t.settlements_paid_cents,
    t.settlements_received_cents,
    (t.bills_paid_cents - t.share_cents
      + t.settlements_paid_cents - t.settlements_received_cents)::bigint as net_cents
  from totals t
  order by t.joined_at, t.user_id;
$$;

-- ---------------------------------------------------------------------------
-- Grants: signed-in users only; anonymous visitors get nothing.
-- ---------------------------------------------------------------------------

revoke all on function public.household_monthly_summary(uuid, date) from public;
grant execute on function public.household_monthly_summary(uuid, date) to authenticated;
