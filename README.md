# pip-lite

A flatmates' bills app (households, shared bills and balances) built by Claude Code on a [Nestcore](https://nestcore.io) backend, step by step, in **episode 4** of the Nestcore series: *The build (project memory)*. Every prompt is in [`prompts/`](prompts/), every migration and policy the agent wrote is in [`backend/`](backend/migrations/), and every step has a git tag so you can start from any chapter.

![Sara and Omar share Flat 4B and both see the Internet bill; Lena, who isn't in the household, sees nothing](docs/images/three-phones.png)

*Step 8's check, on three phones: Sara adds "Internet, 300", it appears on Omar's phone, and Lena (not in the household) sees nothing. Results: [docs/checks.md](docs/checks.md).*

> **Use `main` to run the app.** The step tags are the checkpoints as recorded. The app at `step-07-app` had not yet run on a device; its first run found five small bugs, fixed on `main` (listed in [docs/checks.md](docs/checks.md)). Production has not been promoted: the preview is in [docs/promotion-preview.md](docs/promotion-preview.md), and a person presses Apply.

## Follow along

| Chapter | Prompt | Checkpoint | What you should see |
|---|---|---|---|
| 3. One prompt, a whole backend | [prompts/01-backend.md](prompts/01-backend.md) | `git checkout step-01-backend` | `backend/migrations/001-003`: households, members, bills, bill shares; RLS on every table; join codes checked in `join_household()`; 9 decisions saved to project memory |
| 4. Give your agent a memory | none (Nestcore Studio → Memory) | `git checkout step-02-memory` | Studio's Memory tab: decisions, tasks, "Where we left off"; you edit the summary and close a task |
| 5. Everything it needs, in one call | "Load this project's context and tell me where we left off." | `git checkout step-03-context` | A fresh session loads the project context in one call and says where you left off |
| 6. "Why did we do that?" | [prompts/04-why-join-code.md](prompts/04-why-join-code.md) | `git checkout step-04-search` | The agent explains why the join code is checked in a function (in the episode it answered from the code, not from a memory search) |
| 7. Memory off vs memory on | [prompts/03-settle-up.md](prompts/03-settle-up.md) | `git checkout step-05-settle-up` | `004-005`: settlements and `household_balances()`; the measured comparison below |
| 8. Tomorrow starts where today ended | "Add a note field to bills and record why." then "Save the session digest." | `git checkout step-06-digest` | `006_bill_note.sql`; one decision, task, event and digest written to memory |
| 9. The prompt that makes it look like a real app | [prompts/02-app.md](prompts/02-app.md) | `git checkout step-07-app` | `app/`: five Flutter screens in Pip's look (glass cards, shared-element transition, balances that count up) |
| 10. Did it get security right? | none (three accounts + logs) | `git checkout step-08-checks` | [docs/checks.md](docs/checks.md) (results on `main`): the policy; Sara's bill reaches Omar, Lena sees nothing, a wrong join code is refused; 0 slow queries |
| 11. I press ship, not the agent | [prompts/05-promotion-preview.md](prompts/05-promotion-preview.md) | `git checkout step-09-ship` | [docs/promotion-preview.md](docs/promotion-preview.md): every change going to Production; the destructive ones are all `REVOKE`s |

## Run it yourself

1. Create a free Nestcore project at [nestcore.io](https://nestcore.io) and add its Development branch.
2. Connect your agent to it: [episode 2, connecting the agent securely](https://youtu.be/4WZlt2xhkm8).
3. Apply the backend: ask the agent to run [`prompts/01-backend.md`](prompts/01-backend.md), or apply `backend/migrations/` in order with the Nestcore CLI.
4. Create `app/.env` (it's git-ignored) with your Development branch's values from Studio → your project → Development → API keys. Only the public anon key goes here, never a service key:

   ```env
   NESTCORE_API_URL=https://api.nestcore.io
   NESTCORE_ANON_KEY=your_anon_key_here
   ```

5. Run the app:

   ```bash
   cd app
   flutter pub get
   flutter run
   ```

Sign in with an email code, create a household, share its join code with a flatmate, add a bill.

## Memory off vs memory on: what we measured

Same task ([prompts/03-settle-up.md](prompts/03-settle-up.md)), same model, same start commit, a fresh session each run. **On this small project, memory on used more tokens, not fewer.** Full notes: [docs/comparison.md](docs/comparison.md).

| | A1 | A2 | B1 | B2 | avg A | avg B |
|---|---|---|---|---|---|---|
| total | 1,847,365 | 2,225,398 | 2,719,973 | 3,500,143 | 2,036,381.5 | 3,110,058 |
| input | 44 | 50 | 56 | 68 | 47 | 62 |
| output | 19,505 | 26,481 | 33,556 | 42,943 | 22,993 | 38,249.5 |
| cache_create | 72,656 | 81,219 | 92,392 | 105,857 | 76,937.5 | 99,124.5 |
| cache_read | 1,755,160 | 2,117,648 | 2,593,969 | 3,351,275 | 1,936,404 | 2,972,622 |
| files_read | 0 | 0 | 8 | 6 | 0 | 7 |
| shell_file_read_commands | 2 | 3 | 0 | 0 | 2.5 | 0 |
| tool_calls | 21 | 25 | 35 | 38 | 23 | 36.5 |
| memory_calls | 1 | 1 | 2 | 2 | 1 | 2 |
| memory_searches | 0 | 0 | 0 | 0 | 0 | 0 |
| tests | pass (7/7) | pass (7/7) | pass (7/7) | pass (7/7) | pass | pass |
| minutes | 4.2 | 5.3 | 25 | 8.3 | 4.8 | 16.7 |

**saving_pct = round((avgA.total − avgB.total) / avgA.total × 100) = -53%** (negative: the memory-on runs used more tokens).

### Notes (as recorded)

- Memory on (B) used MORE tokens than memory off (A): avg B total is higher than avg A, so saving_pct is negative. All four runs passed the same 7 structural tests.
- Run order A1, A2, B1, B2 (no memory delete API). B1 started from the snapshot memory (9 decisions, 3 open tasks, 17 events). B2 started with B1's memory added (13 decisions incl. 4 settle-up decisions, 22 events, B1's digest saying settlements were added) although Development had been reset; B2 checked the DB, found no settlements table and rebuilt it.
- files_read counts only the Read tool. A1 and A2 read every migration and prompt through one shell loop (cat), so their files_read is 0; shell_file_read_commands counts those shell reads separately. B1 and B2 used the Read tool (8 and 6 files).
- No run called nestcore.memory.search (memory_searches 0 everywhere). B runs loaded memory once with getProjectContext and wrote it back with memory.sync; A runs tried getProjectContext once and were blocked by block-memory.mjs.
- B1 minutes include ~10 min while a Glob permission prompt (search for */pubspec.yaml in d:projects) waited unanswered: the director's approver did not cover Glob; answered manually. Long pauses can let the prompt cache expire, which may raise cache_create for B1.
- B1 was run twice: the first attempt was aborted before any memory write because the director's approver wrongly refused a test call (literal test uuids treated as another project); Development reset and B1 redone from the same start state.
- Runs happened in the main bills-demo folder on branches s05-A1..B2 at b706e84 (byte-identical start files restored before each run), not in worktree folders: the VS Code extension would not start a session in the new worktree paths without a Claude Code folder-trust decision.
- Approvals: every permission prompt was answered "1" (once) by the director's approver, Nestcore migrations.run confirmations accepted by the Elicitation hook; no run switched to auto mode.
- Every run restarted Development from the same state: CLI reset + db push of 001-003 (52 pending changes vs 59 in the original snapshot; tables, RLS, policies, functions, migration checksums identical).
- The extension has no /cost command; data/<run>_cost.png is /usage (account block blacked out), taken after the clip stopped for A2-B2; A1's clip was trimmed before /usage.

## The bill arriving on Omar's phone

<img src="docs/images/bill-arrives-omar.gif" alt="Omar's phone: No bills yet, then Sara's Internet bill (300.00) appears and his balance changes to -150.00" width="300">

Sara adds the bill on her phone; about 3 seconds later it is on Omar's, with the balances split.

## How it fits together

![Architecture: the Flutter app talks to the bills-demo Development branch over HTTPS with row level security; Claude Code works on it through the Nestcore MCP tools and project memory; Production changes only when a person applies the promotion.](docs/architecture.svg)

## The episodes

- Episode 2, connecting the agent securely: https://youtu.be/4WZlt2xhkm8
- Episode 4, the build (this repo): link coming soon

## Want the full version? Pip: Split & Settle

pip-lite is the basic flatmates version. The full app, Pip: Split & Settle, does groups, friends, expenses and settling up.

<a href="https://apps.apple.com/us/app/id6776531893"><img src="docs/images/app-store-badge.svg" alt="Download on the App Store" height="48"></a>
<a href="https://play.google.com/store/apps/details?id=io.orbitnest.pip"><img src="docs/images/google-play-badge.png" alt="Get it on Google Play" height="48"></a>

## License

Code: [MIT](LICENSE). The Pip name and the Pip mascot art in `app/assets/mascots/` are not covered by the MIT license.
