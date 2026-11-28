-- 006_bill_note.sql
-- Bills get an optional free-text note (what the bill covers, a reference,
-- "includes the deposit", ...), so the title can stay a short label.
--
-- Follows the decisions already made:
--   * Same shape as settlements.note (004): nullable text, at most 200
--     characters. Both money records behave the same in the app.
--   * Nullable with no default: existing bills and existing clients keep
--     working unchanged, and adding the column does not rewrite the table.
--
-- Access needs no new grant or policy:
--   * authenticated already has table-level select/insert/update on
--     public.bills (001), which covers new columns.
--   * Members of the household can read it (bills_select_member,
--     backend/migrations/002_household_bills_policies.sql:55), and only the
--     bill's creator, while still a member, can set or change it
--     (bills_insert_member_as_creator, :59; bills_update_creator, :66).
--   * bills_guard_update keeps updated_at current when a note is edited.

alter table public.bills
  add column note text
  constraint bills_note_length check (note is null or char_length(note) <= 200);
