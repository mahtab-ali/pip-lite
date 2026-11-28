# pip-lite

A flatmates' bills app (households, shared bills and balances) built by Claude Code on a [Nestcore](https://nestcore.io) backend, step by step, in **episode 4** of the Nestcore series: *The build (project memory)*. Every prompt is in [`prompts/`](prompts/), every migration and policy the agent wrote is in [`backend/`](backend/migrations/), and every step has a git tag so you can start from any chapter.

![Sara and Omar share Flat 4B and both see the Internet bill; Lena, who isn't in the household, sees nothing](docs/images/three-phones.png)

*Step 8's check, on three phones: Sara adds "Internet, 300", it appears on Omar's phone, and Lena (not in the household) sees nothing. Results: [docs/checks.md](docs/checks.md).*

## Follow along

> **Use `main` to run the app.** Each tag below is the code as it stood at the end of that chapter, so you can read along. The app's later fixes are only on `main`, so build and run from `main`.

| Chapter | Prompt | Checkpoint | What you should see |
|---|---|---|---|
| 3. One prompt, a whole backend | [prompts/01-backend.md](prompts/01-backend.md) | `git checkout step-01-backend` | `backend/migrations/001-003`: households, members, bills, bill shares; RLS on every table; join codes checked in `join_household()`; 9 decisions saved to project memory |
| 4. Give your agent a memory | none (Nestcore Studio → Memory) | `git checkout step-02-memory` | Studio's Memory tab: decisions, tasks, "Where we left off"; you edit the summary and close a task |
| 5. Everything it needs, in one call | "Load this project's context and tell me where we left off." | `git checkout step-03-context` | A fresh session loads the project context in one call and says where you left off |
| 6. "Why did we do that?" | "Why is the join code checked in a function and not in the app?" | `git checkout s10-start` | A fresh session searches project memory and finds the decision behind `join_household()` |
| 7. Memory off vs memory on | [prompts/06-09](prompts/) (four days) | `git checkout step-10-memory-test` | [docs/comparison.md](docs/comparison.md): four days, memory on vs off, same rules; each day's result is on the branches `s10-B1` (on) and `s10-A1` (off) |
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

Four days of work, a fresh session each day, the same rules for both arms (CLAUDE.md, "How to work"); the only difference is a hook that refuses memory calls when memory is off. **Over the four days, memory on used 17% fewer tokens, 13% fewer requests and cost about 12% less** (one run per arm; the day-to-day spread is large). Full table, checks and notes: [docs/comparison.md](docs/comparison.md), which also keeps the first, flawed test and why it was flawed.

| day | arm | requests | total tokens | est. USD | minutes | checks |
|---|---|---|---|---|---|---|
| 1 · monthly summary | memory on | 15 | 1,267,267 | 1.30 | 3 | pass |
| 1 · monthly summary | memory off | 22 | 2,001,481 | 1.61 | 5 | pass |
| 2 · leave a household | memory on | 17 | 1,807,840 | 1.90 | 6.1 | fail (2) |
| 2 · leave a household | memory off | 27 | 3,254,799 | 2.94 | 9.2 | fail (2) |
| 3 · creator edits bills | memory on | 29 | 3,067,055 | 2.10 | 6.3 | fail (2) |
| 3 · creator edits bills | memory off | 14 | 1,241,270 | 1.06 | 1.9 | fail (2) |
| 4 · bill categories | memory on | 23 | 2,186,921 | 1.58 | 4.5 | fail (3) |
| 4 · bill categories | memory off | 33 | 3,506,839 | 2.22 | 6.4 | fail (3) |
| **4 days** | **memory on** | **84** | **8,329,083** | **6.88** | **19.9** | 1/4 pass |
| **4 days** | **memory off** | **96** | **10,004,389** | **7.83** | **22.5** | 1/4 pass |

saving = (memory off − memory on) / memory off: total tokens 17%, weighted cost 14%, requests 13%. Est. USD at Opus 5.5 API list prices. Both arms got the same check results; the failures are strict "nothing earlier changed" checks that both agents tripped with the same design (see the notes).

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
