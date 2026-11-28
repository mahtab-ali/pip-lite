-- 009_leave_household_policies.sql
-- Policy changes for leaving a household (008).
--
--   * household_members_delete_self (backend/migrations/002_household_bills_policies.sql:45)
--     is dropped: members leave with leave_household(), which keeps the row
--     and its history, and clients no longer have a DELETE grant (008).
--   * households_select_member (002:20) let the creator always see their
--     household, because owners could not leave. Now the creator can leave as
--     the last member, so that exception is kept only for the creating
--     INSERT ... RETURNING, before the owner membership row exists.
--   * households_update_creator (002:28) checked only created_by; it now also
--     needs the creator to still be a member, so a closed household (its
--     creator left last) cannot be renamed.
--   * Every other policy already uses is_household_member(), which ignores
--     former members since 008, so a member who left loses access to the
--     household's members, bills, shares and settlements with no other change.

drop policy household_members_delete_self on public.household_members;

-- No DELETE policy: membership rows are kept; leaving sets left_at.

drop policy households_select_member on public.households;

create policy households_select_member on public.households
  for select to authenticated
  using (
    public.is_household_member(id)
    or (created_by = public.current_user_id() and public.household_has_no_members(id))
  );

drop policy households_update_creator on public.households;

create policy households_update_creator on public.households
  for update to authenticated
  using (created_by = public.current_user_id() and public.is_household_member(id))
  with check (created_by = public.current_user_id() and public.is_household_member(id));
