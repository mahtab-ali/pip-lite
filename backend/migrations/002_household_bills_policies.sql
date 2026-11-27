-- 002_household_bills_policies.sql
-- Row level security policies for the household bills tables.
-- RLS is already enabled on all four tables (001). Every policy is for the
-- authenticated role only; anything without a policy is denied.
--
-- Rules:
--   * A user sees only households they belong to, and only those households'
--     members, bills and shares.
--   * Only the person who added a bill can edit or delete it (and its shares).
--   * Nobody can delete a household (it would delete other people's bills).
--   * Membership is created only by join_household() / the creator trigger.

-- ---------------------------------------------------------------------------
-- households
-- ---------------------------------------------------------------------------

-- created_by is included so INSERT ... RETURNING works before the owner
-- membership row (added by trigger) is visible. Owners cannot leave, so the
-- creator is always a member anyway.
create policy households_select_member on public.households
  for select to authenticated
  using (public.is_household_member(id) or created_by = public.current_user_id());

create policy households_insert_as_creator on public.households
  for insert to authenticated
  with check (created_by = public.current_user_id());

create policy households_update_creator on public.households
  for update to authenticated
  using (created_by = public.current_user_id())
  with check (created_by = public.current_user_id());

-- No DELETE policy: households cannot be deleted by clients.

-- ---------------------------------------------------------------------------
-- household_members
-- ---------------------------------------------------------------------------

create policy household_members_select_same_household on public.household_members
  for select to authenticated
  using (public.is_household_member(household_id));

-- A member may leave; the owner may not. Leaving is blocked by foreign keys
-- while the member still has bills they paid or shares they owe.
create policy household_members_delete_self on public.household_members
  for delete to authenticated
  using (user_id = public.current_user_id() and role = 'member');

-- No INSERT/UPDATE policies: use public.join_household(code).

-- ---------------------------------------------------------------------------
-- bills
-- ---------------------------------------------------------------------------

create policy bills_select_member on public.bills
  for select to authenticated
  using (public.is_household_member(household_id));

create policy bills_insert_member_as_creator on public.bills
  for insert to authenticated
  with check (
    created_by = public.current_user_id()
    and public.is_household_member(household_id)
  );

create policy bills_update_creator on public.bills
  for update to authenticated
  using (
    created_by = public.current_user_id()
    and public.is_household_member(household_id)
  )
  with check (
    created_by = public.current_user_id()
    and public.is_household_member(household_id)
  );

create policy bills_delete_creator on public.bills
  for delete to authenticated
  using (
    created_by = public.current_user_id()
    and public.is_household_member(household_id)
  );

-- ---------------------------------------------------------------------------
-- bill_shares
-- ---------------------------------------------------------------------------

create policy bill_shares_select_member on public.bill_shares
  for select to authenticated
  using (public.is_household_member(household_id));

create policy bill_shares_insert_bill_creator on public.bill_shares
  for insert to authenticated
  with check (
    public.is_household_member(household_id)
    and exists (
      select 1 from public.bills b
      where b.id = bill_shares.bill_id
        and b.created_by = public.current_user_id()
    )
  );

create policy bill_shares_update_bill_creator on public.bill_shares
  for update to authenticated
  using (
    public.is_household_member(household_id)
    and exists (
      select 1 from public.bills b
      where b.id = bill_shares.bill_id
        and b.created_by = public.current_user_id()
    )
  )
  with check (
    public.is_household_member(household_id)
    and exists (
      select 1 from public.bills b
      where b.id = bill_shares.bill_id
        and b.created_by = public.current_user_id()
    )
  );

create policy bill_shares_delete_bill_creator on public.bill_shares
  for delete to authenticated
  using (
    public.is_household_member(household_id)
    and exists (
      select 1 from public.bills b
      where b.id = bill_shares.bill_id
        and b.created_by = public.current_user_id()
    )
  );
