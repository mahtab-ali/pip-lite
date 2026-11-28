# Episode 4, step 5: memory off (A) vs memory on (B)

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

## Notes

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
