-- 008_leave_household_schema.sql
-- Leaving a household: a member calls leave_household(household_id).
--
-- Rules:
--   * Their past bills, shares and settlements stay. Leaving keeps the
--     membership row and stamps left_at, so the composite membership foreign
--     keys on bills, bill_shares and settlements (001, 004) still hold.
--   * They cannot leave while they owe money or are owed money: their
--     household_balances() figure (004) must be exactly zero.
--   * The person who created the household (households.created_by) cannot
--     leave while anyone else is still in it. Once they leave as the last
--     member, the household is closed: its join code stops working.
--
-- Follows the decisions already made:
--   * Membership rows are written only by server functions and the creator
--     trigger (001); clients now lose their DELETE grant too, and the old
--     household_members_delete_self policy is dropped in 009.
--   * Every policy decides access with is_household_member() (002, 005); it
--     now ignores rows with left_at set, so a former member loses access to
--     the household, its members, bills, shares and settlements at once.
--   * Balances use the single formula and sign from household_balances() (004).
--   * Errors use SQLSTATEs like join_household(): 28000 not signed in,
--     42501 not allowed, P0002 invalid join code, 55000 for a rule that
--     blocks leaving right now.
--   * Nullable column with no default (as in 006): existing rows are current
--     members, and adding the column does not rewrite the table.
--
-- Choices made here:
--   * A former member's balance must stay zero, so money records that
--     involve them are frozen: nobody can add a bill they pay or a share they
--     owe, record a settlement to them, change the amount of those records or
--     delete them. Titles and notes can still be edited.
--   * Rejoining with the code reactivates the same membership row (history
--     stays linked; joined_at becomes the rejoin time).
--   * Leaving and joining lock the household row, and every money change that
--     involves a member takes a key-share lock on that member's current
--     membership row, so a leave cannot race a new bill, share or settlement.

-- ---------------------------------------------------------------------------
-- Column
-- ---------------------------------------------------------------------------

alter table public.household_members
  add column left_at timestamptz;

-- ---------------------------------------------------------------------------
-- Membership check: former members are not members (used by every policy)
-- ---------------------------------------------------------------------------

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

-- True only while a household's creating INSERT runs, before the creator
-- trigger adds the owner row. Lets INSERT ... RETURNING see the new household
-- (policy in 009) without letting a creator who left keep seeing it.
create function public.household_has_no_members(p_household_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select not exists (
    select 1 from public.household_members m where m.household_id = p_household_id
  );
$$;

-- True when p_user_id is a current member; locks that membership row in
-- key-share mode until the transaction ends, so leave_household() (which
-- locks it for update) waits for this change, or this change waits for the
-- leave and then sees left_at. Used only by the guard triggers below.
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
    and m.left_at is null
  for key share;
  return found;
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
  v_user       uuid := public.current_user_id();
  v_created_by uuid;
  v_balance    bigint;
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;

  -- One leave or join at a time per household.
  select h.created_by into v_created_by
  from public.households h
  where h.id = p_household_id
  for no key update;

  perform 1
  from public.household_members m
  where m.household_id = p_household_id
    and m.user_id = v_user
    and m.left_at is null
  for update;

  if v_created_by is null or not found then
    raise exception 'not a member of this household' using errcode = '42501';
  end if;

  if v_created_by = v_user and exists (
    select 1 from public.household_members m
    where m.household_id = p_household_id
      and m.user_id <> v_user
      and m.left_at is null
  ) then
    raise exception 'the person who created the household cannot leave while others are still in it'
      using errcode = '55000';
  end if;

  select b.balance_cents into v_balance
  from public.household_balances(p_household_id) b
  where b.user_id = v_user;

  if coalesce(v_balance, 0) < 0 then
    raise exception 'settle up before leaving: you owe % cents', -v_balance using errcode = '55000';
  elsif v_balance > 0 then
    raise exception 'settle up before leaving: you are owed % cents', v_balance using errcode = '55000';
  end if;

  update public.household_members m
  set left_at = now()
  where m.household_id = p_household_id
    and m.user_id = v_user;
end;
$$;

-- ---------------------------------------------------------------------------
-- Joining: as in 001, plus rejoining and closed households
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
  where h.join_code = upper(btrim(p_join_code))
  for share;

  -- A household whose last member has left is closed. Same error as a wrong
  -- code, so the code reveals nothing about the household.
  if v_household is null or not exists (
    select 1 from public.household_members m
    where m.household_id = v_household and m.left_at is null
  ) then
    raise exception 'invalid join code' using errcode = 'P0002';
  end if;

  insert into public.household_members (household_id, user_id, role)
  values (v_household, v_user, 'member')
  on conflict (household_id, user_id) do update
    set left_at = null, joined_at = now()
    where household_members.left_at is not null;

  return v_household;
end;
$$;

-- ---------------------------------------------------------------------------
-- Guard triggers: bills, shares and settlements only involve current members
-- ---------------------------------------------------------------------------

create function public.bills_guard_members()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if tg_op = 'INSERT' then
    if not public.lock_current_member(new.household_id, new.paid_by) then
      raise exception 'bills, shares and settlements can only involve current members' using errcode = '42501';
    end if;
  elsif tg_op = 'UPDATE' then
    if (new.amount_cents is distinct from old.amount_cents or new.paid_by is distinct from old.paid_by)
       and not (public.lock_current_member(old.household_id, old.paid_by)
                and public.lock_current_member(new.household_id, new.paid_by)) then
      raise exception 'bills, shares and settlements can only involve current members' using errcode = '42501';
    end if;
  else -- DELETE; its shares are checked by bill_shares_guard_members as they cascade
    if not public.lock_current_member(old.household_id, old.paid_by) then
      raise exception 'bills, shares and settlements can only involve current members' using errcode = '42501';
    end if;
    return old;
  end if;
  return new;
end;
$$;

create trigger bills_guard_members
before insert or update or delete on public.bills
for each row execute function public.bills_guard_members();

create function public.bill_shares_guard_members()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if tg_op = 'INSERT' then
    if not public.lock_current_member(new.household_id, new.user_id) then
      raise exception 'bills, shares and settlements can only involve current members' using errcode = '42501';
    end if;
  elsif tg_op = 'UPDATE' then
    if (new.amount_cents is distinct from old.amount_cents
        or new.user_id is distinct from old.user_id
        or new.household_id is distinct from old.household_id)
       and not (public.lock_current_member(old.household_id, old.user_id)
                and public.lock_current_member(new.household_id, new.user_id)) then
      raise exception 'bills, shares and settlements can only involve current members' using errcode = '42501';
    end if;
  else
    if not public.lock_current_member(old.household_id, old.user_id) then
      raise exception 'bills, shares and settlements can only involve current members' using errcode = '42501';
    end if;
    return old;
  end if;
  return new;
end;
$$;

create trigger bill_shares_guard_members
before insert or update or delete on public.bill_shares
for each row execute function public.bill_shares_guard_members();

-- paid_by, paid_to and household_id cannot be updated (column grants, 004).
create function public.settlements_guard_members()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  r public.settlements := case when tg_op = 'DELETE' then old else new end;
begin
  if (tg_op <> 'UPDATE' or new.amount_cents is distinct from old.amount_cents)
     and not (public.lock_current_member(r.household_id, r.paid_by)
              and public.lock_current_member(r.household_id, r.paid_to)) then
    raise exception 'bills, shares and settlements can only involve current members' using errcode = '42501';
  end if;
  return r;
end;
$$;

create trigger settlements_guard_members
before insert or update or delete on public.settlements
for each row execute function public.settlements_guard_members();

-- ---------------------------------------------------------------------------
-- Reports
-- ---------------------------------------------------------------------------

-- Balances list current members only; a former member's balance is zero by
-- the rules above. Same formula, sign and order as 004.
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

-- Monthly summary (007), with one change: 007 assumed members who left have
-- no rows. Now their history stays, so a former member gets a row for any
-- month they had bills, shares or settlements in; current members still get
-- a row every month. Each month still nets to zero.
create or replace function public.household_monthly_summary(p_household_id uuid, p_month date)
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
    and (m.left_at is null
         or bp.member_id is not null or so.member_id is not null
         or sp.member_id is not null or sr.member_id is not null)
  order by m.joined_at, m.user_id;
$$;

-- ---------------------------------------------------------------------------
-- Grants: signed-in users only; anonymous visitors get nothing.
-- create or replace keeps the existing grants on the replaced functions.
-- ---------------------------------------------------------------------------

-- Leaving is leave_household() only; clients can no longer delete membership.
revoke delete on public.household_members from authenticated;

revoke all on function public.household_has_no_members(uuid) from public;
revoke all on function public.lock_current_member(uuid, uuid) from public;
revoke all on function public.leave_household(uuid) from public;
revoke all on function public.bills_guard_members() from public;
revoke all on function public.bill_shares_guard_members() from public;
revoke all on function public.settlements_guard_members() from public;

-- Called from the households select policy (009), which runs as the caller.
grant execute on function public.household_has_no_members(uuid) to authenticated;
grant execute on function public.leave_household(uuid) to authenticated;
