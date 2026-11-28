-- 008_leave_household.sql
-- Leaving a household.
--
-- Rules:
--   * A member leaves with leave_household(household_id). Their bills, shares
--     and settlements stay: the membership row is kept and stamped with
--     left_at, so every composite foreign key from 001/004 still holds.
--   * Nobody can leave while they owe money or are owed money: their
--     household_balances() figure must be exactly 0.
--   * The person who created the household cannot leave while anyone else is
--     still in it.
--
-- Follows the decisions already made:
--   * Membership changes only go through security-definer functions (like
--     join_household); clients lose the DELETE grant on household_members.
--   * One balance formula: the leave check calls household_balances().
--   * is_household_member() stays the single membership check for every
--     policy; it now means "current member" (left_at is null), so someone who
--     left no longer sees the household's members, bills or settlements.
--   * Signed-in users only; anonymous visitors get nothing.
--
-- Because the row is kept, the foreign keys alone no longer stop a departed
-- member from being added to a new bill or settlement. Guard triggers do that,
-- and they also freeze any bill or settlement that involves a departed member,
-- so the zero balance they left with can never change afterwards.
-- Joining again with the code makes them a current member again.

-- ---------------------------------------------------------------------------
-- Column
-- ---------------------------------------------------------------------------

-- null = current member; a timestamp = left at that time.
alter table public.household_members add column left_at timestamptz;

-- ---------------------------------------------------------------------------
-- Membership helpers
-- ---------------------------------------------------------------------------

-- Current members only. Used by every policy from 002 and 005.
create or replace function public.is_household_member(p_household_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.household_members m
    where m.household_id = p_household_id
      and m.user_id = public.current_user_id()
      and m.left_at is null
  );
$$;

-- True when the signed-in user was a member of this household and left.
-- Used by the households select policy so a creator who left stops seeing it.
create function public.has_left_household(p_household_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.household_members m
    where m.household_id = p_household_id
      and m.user_id = public.current_user_id()
      and m.left_at is not null
  );
$$;

-- Locks the membership row (FOR SHARE) and says whether it is current.
-- The lock makes a concurrent leave wait for this write, or this write wait
-- for the leave, so a member can never leave with a stale balance.
-- Called only from the guard triggers below; not granted to clients.
create function public.lock_current_member(p_household_id uuid, p_user_id uuid)
returns boolean
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $$
begin
  perform 1
  from public.household_members m
  where m.household_id = p_household_id
    and m.user_id = p_user_id
  for share;

  return exists (
    select 1
    from public.household_members m
    where m.household_id = p_household_id
      and m.user_id = p_user_id
      and m.left_at is null
  );
end;
$$;

-- True when the bill's payer or anyone who owes a share on it has left.
-- Locks those membership rows first, for the same reason as above.
-- Called only from the guard triggers below; not granted to clients.
create function public.bill_has_departed_member(p_bill_id uuid)
returns boolean
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $$
declare
  v_household uuid;
  v_paid_by   uuid;
begin
  select b.household_id, b.paid_by into v_household, v_paid_by
  from public.bills b
  where b.id = p_bill_id;

  if v_household is null then
    return false;
  end if;

  perform 1
  from public.household_members m
  where m.household_id = v_household
    and (m.user_id = v_paid_by
         or m.user_id in (select s.user_id from public.bill_shares s where s.bill_id = p_bill_id))
  order by m.user_id
  for share;

  return exists (
    select 1
    from public.household_members m
    where m.household_id = v_household
      and m.left_at is not null
      and (m.user_id = v_paid_by
           or m.user_id in (select s.user_id from public.bill_shares s where s.bill_id = p_bill_id))
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Joining again: a member who left becomes current again with the code.
-- Same function as 001; only the conflict branch changes.
-- ---------------------------------------------------------------------------

create or replace function public.join_household(p_join_code text)
returns uuid
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $$
declare
  v_user      uuid := public.current_user_id();
  v_household uuid;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;

  select h.id into v_household
  from public.households h
  where h.join_code = upper(btrim(p_join_code));

  if v_household is null then
    raise exception 'invalid join code' using errcode = 'P0002';
  end if;

  insert into public.household_members (household_id, user_id, role)
  values (v_household, v_user, 'member')
  on conflict (household_id, user_id) do update
    set left_at = null
    where public.household_members.left_at is not null;

  return v_household;
end;
$$;

-- ---------------------------------------------------------------------------
-- Leaving
-- ---------------------------------------------------------------------------

create function public.leave_household(p_household_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $$
declare
  v_user    uuid := public.current_user_id();
  v_creator uuid;
  v_balance bigint;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;

  -- FOR UPDATE on the household conflicts with the key-share lock a join
  -- takes, so a join and the creator's leave cannot pass each other.
  select h.created_by into v_creator
  from public.households h
  where h.id = p_household_id
  for update;

  if v_creator is null then
    raise exception 'not a member of this household' using errcode = 'P0002';
  end if;

  -- Lock our own membership row: bill and settlement writes that involve us
  -- wait (or we wait for them), so the balance below is final.
  perform 1
  from public.household_members m
  where m.household_id = p_household_id
    and m.user_id = v_user
    and m.left_at is null
  for update;

  if not found then
    raise exception 'not a member of this household' using errcode = 'P0002';
  end if;

  if v_user = v_creator and exists (
    select 1
    from public.household_members m
    where m.household_id = p_household_id
      and m.user_id <> v_user
      and m.left_at is null
  ) then
    raise exception 'the person who created the household cannot leave while anyone else is still in it'
      using errcode = 'P0001',
            hint = 'Everyone else has to leave first.';
  end if;

  -- Same formula as everywhere else: bills paid - shares owed
  -- + settlements paid - settlements received.
  select b.balance_cents into v_balance
  from public.household_balances(p_household_id) b
  where b.user_id = v_user;

  if coalesce(v_balance, 0) <> 0 then
    raise exception 'you cannot leave while you owe or are owed money'
      using errcode = 'P0001',
            detail = format('balance_cents=%s', v_balance),
            hint = 'Settle up first so your balance is 0.';
  end if;

  update public.household_members m
  set left_at = now()
  where m.household_id = p_household_id
    and m.user_id = v_user;
end;
$$;

-- ---------------------------------------------------------------------------
-- Balances and monthly summary
--
-- household_balances(): current members only. Departed members always have 0
-- (they could only leave at 0 and their records are frozen), so the balances
-- still sum to zero.
-- household_monthly_summary(): current members, plus a departed member in any
-- month where they had activity, so past months still sum to zero and still
-- add up to household_balances(). Same signatures, formulas and grants.
-- ---------------------------------------------------------------------------

create or replace function public.household_balances(p_household_id uuid)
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
    and m.left_at is null
  order by m.joined_at, m.user_id;
$$;

create or replace function public.household_monthly_summary(p_household_id uuid, p_month date)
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
      m.left_at,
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
  where t.left_at is null
     or t.bills_paid_cents <> 0
     or t.share_cents <> 0
     or t.settlements_paid_cents <> 0
     or t.settlements_received_cents <> 0
  order by t.joined_at, t.user_id;
$$;

-- ---------------------------------------------------------------------------
-- Guard triggers: no new records for departed members; records that involve
-- a departed member are frozen.
-- ---------------------------------------------------------------------------

create function public.bills_guard_departed()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if tg_op in ('UPDATE', 'DELETE') and public.bill_has_departed_member(old.id) then
    raise exception 'this bill involves a member who has left the household and cannot be changed'
      using errcode = '42501';
  end if;

  if tg_op in ('INSERT', 'UPDATE')
     and not public.lock_current_member(new.household_id, new.paid_by) then
    raise exception 'the payer must be a current member of the household'
      using errcode = '23503';
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;

create trigger bills_guard_departed
before insert or update or delete on public.bills
for each row execute function public.bills_guard_departed();

create function public.bill_shares_guard_departed()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if tg_op in ('UPDATE', 'DELETE') and public.bill_has_departed_member(old.bill_id) then
    raise exception 'this bill involves a member who has left the household and cannot be changed'
      using errcode = '42501';
  end if;

  if tg_op in ('INSERT', 'UPDATE') then
    if public.bill_has_departed_member(new.bill_id) then
      raise exception 'this bill involves a member who has left the household and cannot be changed'
        using errcode = '42501';
    end if;
    if not public.lock_current_member(new.household_id, new.user_id) then
      raise exception 'a share can only be owed by a current member of the household'
        using errcode = '23503';
    end if;
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;

create trigger bill_shares_guard_departed
before insert or update or delete on public.bill_shares
for each row execute function public.bill_shares_guard_departed();

create function public.settlements_guard_departed()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if tg_op in ('UPDATE', 'DELETE')
     and not (public.lock_current_member(old.household_id, old.paid_by)
              and public.lock_current_member(old.household_id, old.paid_to)) then
    raise exception 'this settlement involves a member who has left the household and cannot be changed'
      using errcode = '42501';
  end if;

  if tg_op in ('INSERT', 'UPDATE')
     and not (public.lock_current_member(new.household_id, new.paid_by)
              and public.lock_current_member(new.household_id, new.paid_to)) then
    raise exception 'the payer and recipient must be current members of the household'
      using errcode = '23503';
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;

create trigger settlements_guard_departed
before insert or update or delete on public.settlements
for each row execute function public.settlements_guard_departed();

-- ---------------------------------------------------------------------------
-- Policies
-- ---------------------------------------------------------------------------

-- Leaving goes through leave_household(); deleting the row would either be
-- blocked by the foreign keys or erase history.
drop policy household_members_delete_self on public.household_members;

-- Same as 002, except a creator who has left stops seeing the household.
-- created_by still covers INSERT ... RETURNING before the owner row is visible.
drop policy households_select_member on public.households;
create policy households_select_member on public.households
  for select to authenticated
  using (
    public.is_household_member(id)
    or (created_by = public.current_user_id() and not public.has_left_household(id))
  );

-- ---------------------------------------------------------------------------
-- Grants: signed-in users only; anonymous visitors get nothing.
-- ---------------------------------------------------------------------------

revoke delete on public.household_members from authenticated;
-- left_at is only written by leave_household() and join_household().
revoke insert, update on public.household_members from authenticated;

revoke all on function public.has_left_household(uuid) from public;
revoke all on function public.lock_current_member(uuid, uuid) from public;
revoke all on function public.bill_has_departed_member(uuid) from public;
revoke all on function public.leave_household(uuid) from public;
revoke all on function public.bills_guard_departed() from public;
revoke all on function public.bill_shares_guard_departed() from public;
revoke all on function public.settlements_guard_departed() from public;

grant execute on function public.has_left_household(uuid) to authenticated;
grant execute on function public.leave_household(uuid) to authenticated;
