What: the backend for a household bills app. Tables: households, household_members, bills, bill_shares. A user creates a household and invites flatmates with a join code. A bill has a title, an amount, who paid, and how it is split.
Who sees what: a user sees only the households they belong to, and only the bills and shares of those households. Only the person who added a bill can edit or delete it.
Where: the Development branch only.
Don't: don't touch the auth tables, don't change any other project, don't turn off row level security anywhere.
Prove it: when you're done, list every table with its row level security status and every policy, and record your decisions in project memory.
