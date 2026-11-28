# Step 8: check the agent's work

Three checks, every time.

1. **Read the rule.** The bills policies are in `backend/migrations/002_household_bills_policies.sql` (lines 55-81): members see their household's bills; only the person who added a bill can edit or delete it.

2. **Test it with real accounts.** Three accounts on three phones (Android emulators), signed in with email codes:
   - **Sara** creates the household "Flat 4B". **Omar** joins with its code. **Lena** doesn't join.
   - Sara adds **"Internet, 300"**. It appeared on Omar's phone about 3 seconds later (bill list and balances: Sara +150.00, Omar -150.00).
   - Lena, who isn't in the household, saw neither the bill nor the household.
   - Lena entered a wrong join code (`A1B2C3D4E5`). The server refused it and the app said: *"That code doesn't match any household. Check it and try again."*

   ![Sara, Omar and Lena after Sara added the Internet bill](images/three-phones.png)

3. **Read the logs.** Error logs and slow queries on the Development branch since step 7 started (2026-11-28 08:19 UTC), read through the Nestcore MCP tools:
   - 594 database operations; the slowest took 20 ms; **0 slow queries** (over 1 s); 0 warnings.
   - **2 errors, both "invalid join code"**: the two wrong join codes typed during testing, refused by `join_household()` as intended.

## Found on the first device run (fixed in `main`)

The app at `step-07-app` was built and analyzed but had not yet run against the backend. The first run on a device found five problems, all fixed in commit `34ea4a2` and later:

- Release builds lacked Android's `INTERNET` permission (Flutter's template only adds it to debug builds).
- A first sign-in with a new email needs the sign-up flow (`signUpWithEmail` + `verifySignUp`), not sign-in.
- The app chose its start screen before the SDK had restored a saved session.
- `bigint` columns (`amount_cents`, `balance_cents`) arrive from the data API as strings.
- On Windows, Kotlin incremental compilation fails when the pub cache and the project are on different drives (`kotlin.incremental=false`).
