# Step 8: check the agent's work

Three checks, every time.

1. **Read the rule.** The bills policies are in `backend/migrations/002_household_bills_policies.sql` (lines 55-81): members see their household's bills; only the person who added a bill can edit or delete it.
2. **Test it with real accounts.** Sara and Omar share a household; Lena doesn't. Sara adds "Internet, 300": Omar should see it, Lena should see nothing, and a wrong join code should be refused.
   - Status at this checkpoint: **not run yet.** The app needs `app/.env` (project address + anon key) before it can sign anyone in. See the README's "Run it yourself" to run this check on your own project.
3. **Read the logs.** Error logs and slow queries on the Development branch since step 7 started (2026-11-28 08:19 UTC), read through the Nestcore MCP tools:
   - errors 0 · warnings 0 · slow queries (>1 s) 0 · log entries of any kind 0.
   - Zero entries means nothing hit the backend in that window (the app had not run yet), so this is a quiet log, not proof of a clean run.
