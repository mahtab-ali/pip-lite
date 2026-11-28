-- 005_settlements_policies.sql
-- Row level security policies for settlements. RLS is already enabled (004).
-- Every policy is for the authenticated role only; anything without a policy
-- is denied.
--
-- Rules:
--   * Members see every settlement in their household (balances need them all).
--   * A settlement is recorded by the flatmate who paid it.
--   * Only that payer, while still a member, can edit or delete it.
--   * The recipient's membership is enforced by the foreign key in 004.

create policy settlements_select_member on public.settlements
  for select to authenticated
  using (public.is_household_member(household_id));

create policy settlements_insert_payer on public.settlements
  for insert to authenticated
  with check (
    paid_by = public.current_user_id()
    and public.is_household_member(household_id)
  );

create policy settlements_update_payer on public.settlements
  for update to authenticated
  using (
    paid_by = public.current_user_id()
    and public.is_household_member(household_id)
  )
  with check (
    paid_by = public.current_user_id()
    and public.is_household_member(household_id)
  );

create policy settlements_delete_payer on public.settlements
  for delete to authenticated
  using (
    paid_by = public.current_user_id()
    and public.is_household_member(household_id)
  );
