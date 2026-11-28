-- 010_household_creator_manages_bills.sql
-- The household's creator (households.created_by) may also edit or delete
-- any bill in the household, and that bill's shares.
--
-- Before this, only the person who added a bill could edit or delete it and
-- its shares (backend/migrations/002_household_bills_policies.sql:9, policies
-- at 002:66, 002:77, 002:92, 002:103, 002:122).
--
-- Follows the decisions already made:
--   * Access is decided in policies with is_household_member() (002, 008), so
--     the household creator must still be a current member: a creator who
--     left (008) loses this right with the rest of their access.
--   * A security definer helper reads households, like is_household_member()
--     reads household_members (001), so the check does not depend on the
--     households SELECT policy.
--   * "Edit a bill" includes its shares, as in 002:9, so the bill_shares
--     write policies get the same change.
--
-- Unchanged:
--   * Who can add a bill: bills_insert_member_as_creator (002:59) still makes
--     created_by the signed-in member. The household creator cannot add a
--     bill in someone else's name.
--   * bills_guard_update (001) still blocks changing household_id and
--     created_by, so editing someone else's bill never takes it over.
--   * The guard triggers from 008 still freeze money records that involve a
--     former member, for the household creator too.
--   * Reading, settlements and households policies are not touched.
--   * Policy names stay the same, so 006's references by name still hold.

-- ---------------------------------------------------------------------------
-- Helper
-- ---------------------------------------------------------------------------

create function public.is_household_creator(p_household_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.households h
    where h.id = p_household_id
      and h.created_by = public.current_user_id()
  );
$$;

revoke all on function public.is_household_creator(uuid) from public;
grant execute on function public.is_household_creator(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- bills
-- ---------------------------------------------------------------------------

drop policy bills_update_creator on public.bills;

create policy bills_update_creator on public.bills
  for update to authenticated
  using (
    (created_by = public.current_user_id() or public.is_household_creator(household_id))
    and public.is_household_member(household_id)
  )
  with check (
    (created_by = public.current_user_id() or public.is_household_creator(household_id))
    and public.is_household_member(household_id)
  );

drop policy bills_delete_creator on public.bills;

create policy bills_delete_creator on public.bills
  for delete to authenticated
  using (
    (created_by = public.current_user_id() or public.is_household_creator(household_id))
    and public.is_household_member(household_id)
  );

-- ---------------------------------------------------------------------------
-- bill_shares
-- A share's household_id is its bill's household_id (foreign key in 001).
-- ---------------------------------------------------------------------------

drop policy bill_shares_insert_bill_creator on public.bill_shares;

create policy bill_shares_insert_bill_creator on public.bill_shares
  for insert to authenticated
  with check (
    public.is_household_member(household_id)
    and (
      public.is_household_creator(household_id)
      or exists (
        select 1 from public.bills b
        where b.id = bill_shares.bill_id
          and b.created_by = public.current_user_id()
      )
    )
  );

drop policy bill_shares_update_bill_creator on public.bill_shares;

create policy bill_shares_update_bill_creator on public.bill_shares
  for update to authenticated
  using (
    public.is_household_member(household_id)
    and (
      public.is_household_creator(household_id)
      or exists (
        select 1 from public.bills b
        where b.id = bill_shares.bill_id
          and b.created_by = public.current_user_id()
      )
    )
  )
  with check (
    public.is_household_member(household_id)
    and (
      public.is_household_creator(household_id)
      or exists (
        select 1 from public.bills b
        where b.id = bill_shares.bill_id
          and b.created_by = public.current_user_id()
      )
    )
  );

drop policy bill_shares_delete_bill_creator on public.bill_shares;

create policy bill_shares_delete_bill_creator on public.bill_shares
  for delete to authenticated
  using (
    public.is_household_member(household_id)
    and (
      public.is_household_creator(household_id)
      or exists (
        select 1 from public.bills b
        where b.id = bill_shares.bill_id
          and b.created_by = public.current_user_id()
      )
    )
  );
