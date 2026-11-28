-- 004_settlements_schema.sql
-- Settle-up: a flatmate records a payment they made to another flatmate, and
-- household_balances() reports what each member is owed (or owes).
--
-- Follows the decisions already made for bills:
--   * Money is bigint minor units (amount_cents).
--   * User ids are uuids from auth.uid(); no foreign keys to auth_users.
--   * Composite foreign keys make both the payer and the recipient members of
--     the settlement's household. Like bills and shares, this also stops a
--     member leaving while they still have settlements.
--   * The payer is always the signed-in user: paid_by comes from the server
--     default, clients have no write grant on it, and the insert policy checks it.
--   * Only amount_cents and note can be edited (column grants), so who paid
--     whom and the household never change and no guard trigger is needed.
-- Row level security is enabled straight away; policies are in 005.

-- ---------------------------------------------------------------------------
-- Table
-- ---------------------------------------------------------------------------

create table public.settlements (
  id            uuid        primary key default gen_random_uuid(),
  household_id  uuid        not null references public.households (id) on delete cascade,
  paid_by       uuid        not null default public.current_user_id(),
  paid_to       uuid        not null,
  amount_cents  bigint      not null check (amount_cents > 0),
  note          text        check (note is null or char_length(note) <= 200),
  created_at    timestamptz not null default now(),
  -- Paying yourself is not a settlement.
  check (paid_by <> paid_to),
  -- Payer and recipient must both be members of the household.
  foreign key (household_id, paid_by)
    references public.household_members (household_id, user_id),
  foreign key (household_id, paid_to)
    references public.household_members (household_id, user_id)
);
alter table public.settlements enable row level security;
create index settlements_household_created_idx on public.settlements (household_id, created_at desc);
-- Support the membership foreign keys (checked when a member leaves).
create index settlements_household_paid_by_idx on public.settlements (household_id, paid_by);
create index settlements_household_paid_to_idx on public.settlements (household_id, paid_to);

-- ---------------------------------------------------------------------------
-- Balances
--
-- Per member, in cents:
--   bills paid - shares owed + settlements paid - settlements received
-- Positive means the household owes this member; negative means they owe.
-- Security invoker (the default), so the caller's RLS applies: a non-member
-- sees no members, bills or settlements and gets no rows.
-- ---------------------------------------------------------------------------

create function public.household_balances(p_household_id uuid)
returns table (user_id uuid, balance_cents bigint)
language sql
stable
security invoker
set search_path = public, pg_temp
as $$
  select
    m.user_id,
    (
        coalesce((select sum(b.amount_cents) from public.bills b
                  where b.household_id = m.household_id and b.paid_by = m.user_id), 0)
      - coalesce((select sum(s.amount_cents) from public.bill_shares s
                  where s.household_id = m.household_id and s.user_id = m.user_id), 0)
      + coalesce((select sum(x.amount_cents) from public.settlements x
                  where x.household_id = m.household_id and x.paid_by = m.user_id), 0)
      - coalesce((select sum(x.amount_cents) from public.settlements x
                  where x.household_id = m.household_id and x.paid_to = m.user_id), 0)
    )::bigint as balance_cents
  from public.household_members m
  where m.household_id = p_household_id
  order by m.joined_at, m.user_id;
$$;

-- ---------------------------------------------------------------------------
-- Grants: signed-in users only; anonymous visitors get nothing.
-- ---------------------------------------------------------------------------

revoke all on public.settlements from anon, authenticated;

grant select, delete on public.settlements to authenticated;
-- paid_by is deliberately absent: it always comes from the server default.
grant insert (household_id, paid_to, amount_cents, note) on public.settlements to authenticated;
grant update (amount_cents, note) on public.settlements to authenticated;

revoke all on function public.household_balances(uuid) from public;
grant execute on function public.household_balances(uuid) to authenticated;
