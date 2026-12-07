# Current task

**Phase 0B.1 — GitHub synchronization and shared agent collaboration.**

Implementation status: **PAUSED**. No application development is assigned.

## Authorized closing work

1. Verify `/workspace/LifeBar`, branch `feat/household-shopping-assistant`, starting commit `bb2d00ccbd243ae34488e5fc7b71dc2cec1544d0`, origin and working tree.
2. Create the five root collaboration documents without changing product source or the planning documents under docs/refactor.
3. Review staged documentation and the previously unpushed planning documents for secrets, private data and unintended files; commit only the collaboration files.
4. Run `git push -u origin feat/household-shopping-assistant` without force or merges. Verify the remote branch hash equals the final local commit and record the result in the task completion response.
5. Stop. If authentication, authorization or a remote conflict blocks publication, report the exact blocker and stop.

## Acceptance and stop condition

The five files exist, their links resolve, only collaboration documentation is added by this task, and GitHub's development branch matches the final commit. Independent review and project-owner acceptance remain separate from synchronization success.

After this synchronization task, **implementation must remain paused** until explicit acceptance and a new task assignment replace this file. Do not begin Phase 0C or Phase 1; do not modify Swift, database schemas, AI services or application behavior. Do not push to main.

The approved scope, architecture, migration constraints and roadmap are linked from [AGENTS.md](AGENTS.md). Planned tasks are not authorized tasks. Current evidence is recorded in [DEV_REPORT.md](DEV_REPORT.md); independent acceptance belongs in [REVIEW_REPORT.md](REVIEW_REPORT.md).
