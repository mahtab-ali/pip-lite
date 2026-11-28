# Step 9: promotion preview, Development → Production

Read from the Nestcore MCP tools (`branches.changes`, read-only) on 2026-11-28. The agent shows the preview; promoting is a person's decision, never the agent's.

- **82 schema changes pending:** 16 create table, 7 create function, 3 create trigger, 6 create index, 7 alter table, 17 create policy, 11 grants, 12 revokes, 3 other.
- **12 marked destructive. All 12 are permission removals (`REVOKE`):**
  - #369 `revoke all on households, household_members, bills, bill_shares from anon`
  - #370 `revoke insert, update, delete on households from authenticated` (only `name` is granted back)
  - #374 `revoke insert, update on household_members from authenticated` (membership is written only by `join_household()` and the creator trigger)
  - #376-#381, #414 `revoke all on function … from public` for current_user_id, is_household_member, join_household, households_add_creator, households_guard_update, bills_guard_update, household_balances (then granted to `authenticated` only where needed)
  - #399 `revoke all on migrations from anon, authenticated`
  - #410 `revoke all on settlements from anon, authenticated`
- **No data is dropped.** No `DROP`, `TRUNCATE` or row deletes. Statements that contain the word "delete" are `on delete cascade` foreign keys, `grant … delete` and delete policies.
- **Production unchanged by design:** the episode stops at the preview; nothing was promoted.
