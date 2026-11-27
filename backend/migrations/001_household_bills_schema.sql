-- 001_household_bills_schema.sql
-- Household bills: tables, integrity rules, helper functions, triggers, grants.
--
-- User ids come from auth.uid() (the JWT "sub" claim). There are deliberately
-- no foreign keys to auth_users, so this migration never alters an auth table.
-- Row level security is enabled on every table straight after it is created;
-- the policies themselves live in 002_household_bills_policies.sql.
-- Money is stored as integer minor units (pence/cents) to avoid rounding.

-- ---------------------------------------------------------------------------
-- Helpers used by defaults and policies
-- ---------------------------------------------------------------------------

create function public.current_user_id()
returns uuid
language sql
stable
set search_path = public, pg_temp
as $$
  select nullif(auth.uid(), '')::uuid;
$$;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------

create table public.households (
  id          uuid        primary key default gen_random_uuid(),
  name        text        not null check (char_length(btrim(name)) between 1 and 80),
  -- 10 hex characters from a strong random source (~1.1 trillion codes).
  join_code   text        not null unique
                          default upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10)),
  created_by  uuid        not null default public.current_user_id(),
  created_at  timestamptz not null default now()
);
alter table public.households enable row level security;

create table public.household_members (
  household_id uuid        not null references public.households (id) on delete cascade,
  user_id      uuid        not null,
  role         text        not null default 'member' check (role in ('owner', 'member')),
  joined_at    timestamptz not null default now(),
  primary key (household_id, user_id)
);
alter table public.household_members enable row level security;
create index household_members_user_id_idx on public.household_members (user_id);

create table public.bills (
  id            uuid        primary key default gen_random_uuid(),
  household_id  uuid        not null references public.households (id) on delete cascade,
  title         text        not null check (char_length(btrim(title)) between 1 and 120),
  amount_cents  bigint      not null check (amount_cents > 0),
  paid_by       uuid        not null,
  split_method  text        not null default 'equal' check (split_method in ('equal', 'custom')),
  created_by    uuid        not null default public.current_user_id(),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  -- The payer must be a member of the bill's household.
  foreign key (household_id, paid_by)
    references public.household_members (household_id, user_id),
  -- Lets bill_shares prove its household matches its bill.
  unique (id, household_id)
);
alter table public.bills enable row level security;
create index bills_household_created_idx on public.bills (household_id, created_at desc);

create table public.bill_shares (
  bill_id       uuid   not null,
  household_id  uuid   not null,
  user_id       uuid   not null,
  amount_cents  bigint not null check (amount_cents >= 0),
  primary key (bill_id, user_id),
  -- The share's household must be the bill's household.
  foreign key (bill_id, household_id)
    references public.bills (id, household_id) on delete cascade,
  -- Whoever owes the share must be a member of that household.
  foreign key (household_id, user_id)
    references public.household_members (household_id, user_id)
);
alter table public.bill_shares enable row level security;
create index bill_shares_household_user_idx on public.bill_shares (household_id, user_id);

-- ---------------------------------------------------------------------------
-- Membership check (security definer so policies on household_members can use
-- it without recursing into their own RLS)
-- ---------------------------------------------------------------------------

create function public.is_household_member(p_household_id uuid)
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
  );
$$;

-- ---------------------------------------------------------------------------
-- Joining: the join code is checked here, on the server, because a user who is
-- not yet a member cannot read any household (RLS), and clients cannot insert
-- membership rows directly.
-- ---------------------------------------------------------------------------

create function public.join_household(p_join_code text)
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
  on conflict (household_id, user_id) do nothing;

  return v_household;
end;
$$;

-- ---------------------------------------------------------------------------
-- Triggers
-- ---------------------------------------------------------------------------

-- The creator of a household becomes its owner member automatically.
create function public.households_add_creator()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.household_members (household_id, user_id, role)
  values (new.id, new.created_by, 'owner');
  return new;
end;
$$;

create trigger households_add_creator
after insert on public.households
for each row execute function public.households_add_creator();

-- Who created a household cannot be rewritten.
create function public.households_guard_update()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if new.created_by is distinct from old.created_by then
    raise exception 'created_by cannot be changed' using errcode = '42501';
  end if;
  return new;
end;
$$;

create trigger households_guard_update
before update on public.households
for each row execute function public.households_guard_update();

-- A bill cannot move household or change who added it; updated_at is kept current.
create function public.bills_guard_update()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if new.household_id is distinct from old.household_id
     or new.created_by is distinct from old.created_by then
    raise exception 'household_id and created_by cannot be changed' using errcode = '42501';
  end if;
  new.updated_at := now();
  return new;
end;
$$;

create trigger bills_guard_update
before update on public.bills
for each row execute function public.bills_guard_update();

-- ---------------------------------------------------------------------------
-- Grants: signed-in users only; anonymous visitors get nothing.
-- Membership rows are only written by join_household() and the creator trigger.
-- ---------------------------------------------------------------------------

revoke all on public.households, public.household_members, public.bills, public.bill_shares from anon;

-- Clients may only set a household's name; id, join_code and created_by always
-- come from the server defaults, so nobody can pick a guessable join code.
revoke insert, update, delete on public.households from authenticated;
grant select on public.households to authenticated;
grant insert (name), update (name) on public.households to authenticated;

grant select, delete on public.household_members to authenticated;
revoke insert, update on public.household_members from authenticated;

grant select, insert, update, delete on public.bills, public.bill_shares to authenticated;

revoke all on function public.current_user_id() from public;
revoke all on function public.is_household_member(uuid) from public;
revoke all on function public.join_household(text) from public;
revoke all on function public.households_add_creator() from public;
revoke all on function public.households_guard_update() from public;
revoke all on function public.bills_guard_update() from public;

grant execute on function public.current_user_id() to authenticated;
grant execute on function public.is_household_member(uuid) to authenticated;
grant execute on function public.join_household(text) to authenticated;
