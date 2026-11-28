-- 007_household_monthly_summary.sql
-- Monthly summary: for one household and one calendar month, one row per
-- member with what they paid for bills, their share of bills, what they paid
-- and received in settlements, and their net balance for that month.
--
-- Follows the decisions already made:
--   * Money is bigint minor units; every column is *_cents and sums are cast
--     back to bigint (sum(bigint) is numeric).
--   * net_cents uses the same formula and sign as household_balances() (004):
--       bills paid - shares owed + settlements paid - settlements received
--     Positive means the household owes this member for that month; negative
--     means they owe. Adding up every month gives household_balances().
--   * Security invoker, so the caller's RLS applies exactly as it does for
--     household_balances(): a non-member sees no members, bills, shares or
--     settlements and gets no rows. No new policy is needed; reads are already
--     covered by bills_select_member (backend/migrations/002_household_bills_policies.sql:55),
--     bill_shares_select_member (:88) and settlements_select_member
--     (backend/migrations/005_settlements_policies.sql:12).
--   * Execute is revoked from public and granted to authenticated only.
--   * Members are listed in the same order as household_balances().
--
-- Choices made here:
--   * The month is given as any date in it (p_month); it is truncated to the
--     first day. Months are calendar months in UTC, as a half-open range
--     [first day 00:00 UTC, first day of next month 00:00 UTC).
--   * A bill counts in the month of bills.created_at (the only date a bill
--     has), and its shares count in that same month, so a month always
--     balances: the sum of net_cents over members is zero when shares add up
--     to the bill. A settlement counts in the month of settlements.created_at.
--   * Every current member gets a row, with zeros for a quiet month. Members
--     who left have no rows to report: the membership foreign keys stop a
--     member leaving while they still have bills, shares or settlements.

create function public.household_monthly_summary(p_household_id uuid, p_month date)
returns table (
  user_id                    uuid,
  bills_paid_cents           bigint,
  bill_shares_cents          bigint,
  settlements_paid_cents     bigint,
  settlements_received_cents bigint,
  net_cents                  bigint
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
  month_bills as (
    select b.id, b.paid_by, b.amount_cents
    from public.bills b
    cross join bounds
    where b.household_id = p_household_id
      and b.created_at >= bounds.month_start
      and b.created_at <  bounds.month_end
  ),
  bills_paid as (
    select mb.paid_by as member_id, sum(mb.amount_cents)::bigint as cents
    from month_bills mb
    group by mb.paid_by
  ),
  shares_owed as (
    select s.user_id as member_id, sum(s.amount_cents)::bigint as cents
    from public.bill_shares s
    join month_bills mb on mb.id = s.bill_id
    where s.household_id = p_household_id
    group by s.user_id
  ),
  month_settlements as (
    select x.paid_by, x.paid_to, x.amount_cents
    from public.settlements x
    cross join bounds
    where x.household_id = p_household_id
      and x.created_at >= bounds.month_start
      and x.created_at <  bounds.month_end
  ),
  settlements_paid as (
    select ms.paid_by as member_id, sum(ms.amount_cents)::bigint as cents
    from month_settlements ms
    group by ms.paid_by
  ),
  settlements_received as (
    select ms.paid_to as member_id, sum(ms.amount_cents)::bigint as cents
    from month_settlements ms
    group by ms.paid_to
  )
  select
    m.user_id,
    coalesce(bp.cents, 0)  as bills_paid_cents,
    coalesce(so.cents, 0)  as bill_shares_cents,
    coalesce(sp.cents, 0)  as settlements_paid_cents,
    coalesce(sr.cents, 0)  as settlements_received_cents,
    (  coalesce(bp.cents, 0)
     - coalesce(so.cents, 0)
     + coalesce(sp.cents, 0)
     - coalesce(sr.cents, 0))::bigint as net_cents
  from public.household_members m
  left join bills_paid           bp on bp.member_id = m.user_id
  left join shares_owed          so on so.member_id = m.user_id
  left join settlements_paid     sp on sp.member_id = m.user_id
  left join settlements_received sr on sr.member_id = m.user_id
  where m.household_id = p_household_id
  order by m.joined_at, m.user_id;
$$;

-- ---------------------------------------------------------------------------
-- Grants: signed-in users only; anonymous visitors get nothing.
-- ---------------------------------------------------------------------------

revoke all on function public.household_monthly_summary(uuid, date) from public;
grant execute on function public.household_monthly_summary(uuid, date) to authenticated;
