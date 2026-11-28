# Memory off vs memory on

## Test 2: four days, same rules

Four days of work on the same backend (prompts 06-09: a monthly summary, leaving a household, letting the household's creator edit bills, bill categories), each day a fresh Claude Code session that starts where the previous day stopped. Memory on (B) and memory off (A) follow the same "How to work" rules in [CLAUDE.md](../CLAUDE.md): load the context in one call, search memory first to find out why something was done, read several files in one command, save decisions at the end. The only difference between the arms is a hook that refuses every memory call in A. The checks in [tests/s10_checks.mjs](../tests/s10_checks.mjs) were written before the first run.

What changed from Test 1, and why:
- **Several sessions, not one.** Memory pays off when a new session needs what an earlier one decided, so the test runs four days in a row.
- **Both arms get the same working rules.** In Test 1 nothing told the memory-on agent to use memory first; it loaded memory and then read every file anyway.
- **Same way of reading files.** The rules ask both arms to read several files in one command, so neither pays for one round trip per file.
- **Fresh memory start.** Development was reset before each chain and checked against the same start state; memory on started from the project's memory, not from another run's.
- **No waiting on prompts.** Both arms ran without approval prompts, so no run sat idle while its cache expired.

Model claude-opus-5-5. Start commit s10-start 7db9b19. CLAUDE.md sha256 c7c159a05158d7754a2a64842a9380694f24cfdd0d40b9fff7a76b01dd4a6fb6. Checks: tests/s10_checks.mjs (c00cdb0, sha256 308240bc3ff1e40159f093401f1f664c1b5c618f6787028e9b09fe30b530f0e6). Chains per arm: 1 (B1, A1).

| run | day | requests | tool_calls | nestcore_execute_calls | memory_calls | memory_searches | files_read | input | output | cache_create | cache_read | total | cost_weighted | est_usd | minutes | checks |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| B1 | 1 | 15 | 17 | 8 | 2 | 1 | 4 | 30 | 13,972 | 98,313 | 1,154,952 | 1,267,267 | 308,276 | 1.2971 | 3 | pass |
| B1 | 2 | 17 | 19 | 10 | 3 | 2 | 6 | 33 | 33,447 | 112,643 | 1,661,717 | 1,807,840 | 474,243 | 1.9026 | 6.1 | FAIL: earlier_policies_intact, earlier_functions_intact |
| B1 | 3 | 29 | 31 | 19 | 4 | 2 | 6 | 57 | 32,857 | 107,170 | 2,926,971 | 3,067,055 | 591,002 | 2.1001 | 6.3 | FAIL: earlier_policies_intact, earlier_functions_intact |
| B1 | 4 | 23 | 25 | 13 | 4 | 2 | 7 | 45 | 21,830 | 90,718 | 2,074,328 | 2,186,921 | 430,025 | 1.5774 | 4.5 | FAIL: earlier_policies_intact, earlier_functions_intact, d4_summary_has_category_totals |
| A1 | 1 | 22 | 25 | 15 | 1 | 0 | 2 | 43 | 25,817 | 89,664 | 1,885,957 | 2,001,481 | 429,804 | 1.611 | 5 | pass |
| A1 | 2 | 27 | 35 | 9 | 1 | 1 | 7 | 53 | 50,715 | 164,476 | 3,039,555 | 3,254,799 | 763,179 | 2.9382 | 9.2 | FAIL: earlier_policies_intact, earlier_functions_intact |
| A1 | 3 | 14 | 16 | 3 | 1 | 1 | 6 | 27 | 8,798 | 81,668 | 1,150,777 | 1,241,270 | 261,180 | 1.0596 | 1.9 | FAIL: earlier_policies_intact, earlier_functions_intact |
| A1 | 4 | 33 | 38 | 22 | 1 | 0 | 7 | 66 | 33,574 | 109,289 | 3,363,910 | 3,506,839 | 640,938 | 2.2188 | 6.4 | FAIL: earlier_policies_intact, earlier_functions_intact, d4_summary_has_category_totals |

**Chain totals**

| chain | requests | tool_calls | nestcore_execute_calls | memory_calls | memory_searches | files_read | input | output | cache_create | cache_read | total | cost_weighted | est_usd | minutes | days with every check passing |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| B1 | 84 | 92 | 50 | 13 | 7 | 23 | 165 | 102,106 | 408,844 | 7,817,968 | 8,329,083 | 1,803,546 | 6.8772 | 19.9 | 1/4 |
| A1 | 96 | 114 | 49 | 4 | 2 | 22 | 189 | 118,904 | 445,097 | 9,440,199 | 10,004,389 | 2,095,101 | 7.8276 | 22.5 | 1/4 |

**saving_pct = round((A − B) / A × 100)** (negative = memory on cost more): total tokens **17%**, cost_weighted **14%**, requests **13%**, est_usd 12%.

saving_pct = round((A - B) / A * 100); negative = memory on cost more. cost_weighted = input + 1.25*cache_create + 0.1*cache_read + 5*output (input-token units). est_usd at Opus 5.5 list prices: $4 input, $5 5-min cache write, $8 1-hour cache write, $0.20 cache read, $20 output per million tokens (platform.claude.com/docs/en/about-claude/pricing).

Start memory: 15 decisions, 6 open tasks, 0 features, 29 events; latest digest "Bill note field (profile digest, Sat Nov 28)". Search mode: keyword matching (fallback): Studio > Memory shows "Semantic search is degraded: the embedding provider is failing, so memory search uses keyword matching until it recovers" (seen in studio/ep004_studio_s10_memory.mp4 at the end of the test; memory.search itself does not report its mode). Scores seen: off-camera "join code" 0.097-0.119; search shot 0.457 (one row) after an earlier query with no rows..

First-request cache state per run (cache_read / cache_create tokens): B1 d1 0/39119; B1 d2 24410/14514; B1 d3 24410/14505; B1 d4 24410/14485; A1 d1 24410/14527; A1 d2 0/38928; A1 d3 24410/14503; A1 d4 24410/14487.

### Notes

- **One chain per arm.** Nestcore has no memory delete or restore method (checked with `nestcore search`), so a second memory-on chain would have started on top of B1's memory. Each number is one run: the per-day spread is large (B1 day 3 cost about twice A1 day 3; A1 days 1, 2 and 4 cost more than B1's), so treat the totals as one measurement, not an average.
- **Order and state.** Search shot, then B1 days 1-4, then A1 days 1-4. Development was reset (`nestcore branches reset --yes`) and migrations 001-006 pushed before B1 and again before A1; both starts were checked identical to the s10-start baseline (tables, RLS, functions, policies, migration checksums, auth fingerprint). Day N of a chain started from what day N-1 of the same chain left (files on the s10-<RUN> branch, database as applied).
- **Same rules both arms.** CLAUDE.md, the four prompts and the arm settings were byte-identical to the kit (sha256 checked before every run). The only difference: settings.A.json adds block-memory.mjs, which refused every memory call in A1 (one refused call per day; the memory_calls/memory_searches counted for A1 are those refused calls).
- **Permission mode.** Claude Code 2.1.332 did not apply the kit's `defaultMode: bypassPermissions` from settings.local.json (the dry run stopped at an approval prompt), so every run was launched with `--permission-mode bypassPermissions`, the same flag in both arms. No dialog appeared in any measured run; nobody typed into a run window.
- **Cache.** The runs were at least 365 s apart, but Claude Code writes the prompt cache with a 1-hour TTL, so most runs began with the shared 24,410-token system prefix already cached. B1 day 1 and A1 day 2 began fully cold (A1 day 2 started 64 min after day 1: the PC appears to have slept during the driver's wait). First-request cache state per run is listed above; the difference is at most ~$0.19 per run.
- **Checks are structural.** tests/s10_checks.mjs was frozen (c00cdb0) before the first run. Nestcore's executeSql guard rejects the rolled-back test-user block and the harness role bypasses RLS, so live behaviour (non-member gets no rows; leave refused while owing; creator edits another member's bill) was not run; day 2's refusals are read from the leave function's source. Both arms got identical check results: day 1 pass; days 2-4 fail `earlier_policies_intact`/`earlier_functions_intact` because both agents chose a soft leave (`left_at`) that redefines `is_household_member` and `join_household` and replaces `households_select_member` (all day-2 and day-3 checks pass); day 4 fails `d4_summary_has_category_totals` in both because both put the category totals in a companion function instead of changing the day-1 summary.
- **minutes** = transcript time from the prompt to the end of the turn. **files_read** = Read tool files + files named in shell read commands (globs expanded against the run folder after the chain).
- **est_usd** uses list API prices; the runs were on a Claude Max subscription, so this is an equivalent, not a bill.
- No run was rerun; no number was adjusted.

## Test 1, and why it was flawed

One task in one session on a tiny repo, which is where memory has the least to offer. The memory-on agent was never told to use memory first, never searched it, and read files one call at a time, while memory-off read them all with one shell command; since about 95% of tokens are cache reads, tokens followed the number of round trips. B2 started with B1's leftover memory, and B1 waited 10 minutes on a permission prompt. Test 1's numbers are kept below exactly as measured.

Same task (prompts/03-settle-up.md), same model (claude-opus-5-5), same start commit (b706e84), same CLAUDE.md (sha256 5bb965e23b9c…), fresh session each run. Token counts from count_tokens.mjs on each run's transcript (task turn only).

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

### Notes

- Memory on (B) used MORE tokens than memory off (A): avg B total is higher than avg A, so saving_pct is negative. All four runs passed the same 7 structural tests.
- Run order A1, A2, B1, B2 (no memory delete API). B1 started from the snapshot memory (9 decisions, 3 open tasks, 17 events). B2 started with B1's memory added (13 decisions incl. 4 settle-up decisions, 22 events, B1's digest saying settlements were added) although Development had been reset; B2 checked the DB, found no settlements table and rebuilt it.
- files_read counts only the Read tool. A1 and A2 read every migration and prompt through one shell loop (cat), so their files_read is 0; shell_file_read_commands counts those shell reads separately. B1 and B2 used the Read tool (8 and 6 files).
- No run called nestcore.memory.search (memory_searches 0 everywhere). B runs loaded memory once with getProjectContext and wrote it back with memory.sync; A runs tried getProjectContext once and were blocked by block-memory.mjs.
- B1 minutes include ~10 min while a Glob permission prompt (search for */pubspec.yaml in d:projects) waited unanswered: the director's approver did not cover Glob; answered manually. Long pauses can let the prompt cache expire, which may raise cache_create for B1.
- B1 was run twice: the first attempt was aborted before any memory write because the director's approver wrongly refused a test call (literal test uuids treated as another project); Development reset and B1 redone from the same start state.
- Runs happened in D:\projects\bills-demo on branches s05-A1..B2 at b706e84 (byte-identical start files restored before each run), not in worktree folders: the VS Code extension would not start a session in the new worktree paths without a Claude Code folder-trust decision.
- Approvals: every permission prompt was answered "1" (once) by the director's approver, Nestcore migrations.run confirmations accepted by the Elicitation hook; no run switched to auto mode.
- Every run restarted Development from the same state: CLI reset + db push of 001-003 (52 pending changes vs 59 in the original snapshot; tables, RLS, policies, functions, migration checksums identical).
- The extension has no /cost command; data/<run>_cost.png is /usage (account block blacked out), taken after the clip stopped for A2-B2; A1's clip was trimmed before /usage.
