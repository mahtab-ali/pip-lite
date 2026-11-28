# Episode 4 recording workspace

Work only on the bills-demo Development branch. Its verified branch ID is 9ad16a5d-b898-4321-89e8-56f5f0909147. Pass that exact branch ID to project-scoped Nestcore calls; never list projects on camera. Use only safe fields from tool responses. Never display admin identity, keys, environment variables, credential files or unrelated account/project details. Do not expose system paths containing the Windows username. Never promote to Production. Keep changes local to the demo.

Save the actual backend migrations and policies in backend/ for the video and viewer checkpoints. Use the workspace-relative file name and line number when referring to a policy.

## How to work (both test runs use these same rules)

- Start every session with one Nestcore `execute` call that loads the project context with the schema: `nestcore.memory.getProjectContext({ projectId, includeSchema: true })`. If project memory is turned off, load the schema with `nestcore.db.getSchema` instead and run `git log --oneline -15`.
- To find out why something was done, or how something already works, search project memory first (`nestcore.memory.search`). Put several Nestcore calls in one `execute` script instead of one call each.
- Open a file only when you're about to change it, or when memory and the schema don't answer the question. Read several files with one command, not one call per file.
- Don't ask questions during a task. Pick the reasonable option and say which one you picked.
- When you've changed something, finish with one `nestcore.memory.sync`: decisions with their reason, tasks, events, and a short digest of where you stopped. If nothing changed, skip it.
