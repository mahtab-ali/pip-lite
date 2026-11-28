-- 009_household_creator_edits_bills.sql
-- The household's creator can edit or delete any bill in the household, and
-- that bill's shares, as well as the person who added the bill.
--
-- Amends the decision "only the bill's creator (who must still be a member)
-- can update or delete a bill or its shares" (002). Everything else stays:
--   * Both people must be current members (is_household_member, 008).
--   * Adding a bill is still only as yourself (bills_insert_member_as_creator,
--     002:59): created_by is always the person who added it.
--   * bills_guard_update (001) still stops household_id and created_by from
--     changing, so the household creator's edits keep the original author.
--   * The 008 guard triggers still freeze bills involving a departed member,
--     for everyone, the household creator included.
--   * Reads, settlements, households and membership are unchanged.

-- ---------------------------------------------------------------------------
-- Helper
-- ---------------------------------------------------------------------------

-- True when the signed-in user created this household and is still a current
-- member of it. Security definer like is_household_member, so policies can
-- call it without depending on the households select policy.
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
  )
  and public.is_household_member(p_household_id);
$$;

revoke all on function public.is_household_creator(uuid) from public;
grant execute on function public.is_household_creator(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- bills: update / delete by the bill's creator or the household's creator
-- ---------------------------------------------------------------------------

drop policy bills_update_creator on public.bills;
drop policy bills_delete_creator on public.bills;

create policy bills_update_creator_or_household_creator on public.bills
  for update to authenticated
  using (
    public.is_household_member(household_id)
    and (
      created_by = public.current_user_id()
      or public.is_household_creator(household_id)
    )
  )
  with check (
    public.is_household_member(household_id)
    and (
      created_by = public.current_user_id()
      or public.is_household_creator(household_id)
    )
  );

create policy bills_delete_creator_or_household_creator on public.bills
  for delete to authenticated
  using (
    public.is_household_member(household_id)
    and (
      created_by = public.current_user_id()
      or public.is_household_creator(household_id)
    )
  );

-- ---------------------------------------------------------------------------
-- bill_shares: insert / update / delete by the bill's creator or the
-- household's creator. A share's household always matches its bill's
-- (composite FK, 001), so the household check can use the share's column.
-- ---------------------------------------------------------------------------

drop policy bill_shares_insert_bill_creator on public.bill_shares;
drop policy bill_shares_update_bill_creator on public.bill_shares;
drop policy bill_shares_delete_bill_creator on public.bill_shares;

create policy bill_shares_insert_bill_or_household_creator on public.bill_shares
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

create policy bill_shares_update_bill_or_household_creator on public.bill_shares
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

create policy bill_shares_delete_bill_or_household_creator on public.bill_shares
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
