# LifeBar development rules

These rules apply to the entire repository. All development instructions and technical reports must be written in English.

## Task authority and collaboration

- Execute only the task defined in [CURRENT_TASK.md](CURRENT_TASK.md). A roadmap entry is not an assignment.
- The project owner assigns tasks and accepts completed work. ChatGPT assists with product planning and independent review; Codex implements the assigned task and reports evidence. GitHub is the shared coordination workspace; chat history alone is not persistent project status.
- Do not automatically start the next task. Wait for explicit acceptance of completed work and an explicit next assignment before beginning another implementation task.
- Keep each task small, focused and independently testable. If a blocker requires expanding scope, document it and obtain a revised assignment before performing the dependent work.
- Preserve existing functionality, user data, original evidence, stable identifiers, history, durable Undo and repository history. Preserve uncommitted/untracked work; inspect branch, HEAD, remotes and status before changes.
- Do not reset history, force-push, merge divergent feature branches or push to main without explicit task authorization. Pushes and publication require task authorization; a completed local commit is not permission to publish.

## Product and architecture

Use the approved planning documents rather than inventing or duplicating product requirements:

- [Product scope](docs/refactor/PRODUCT_SCOPE.md)
- [Architecture proposal](docs/refactor/ARCHITECTURE_PROPOSAL.md)
- [Data migration plan](docs/refactor/DATA_MIGRATION_PLAN.md)
- [Implementation roadmap](docs/refactor/IMPLEMENTATION_ROADMAP.md)
- [Branch reuse assessment](docs/refactor/BRANCH_REUSE_MATRIX.md)
- [Verification baseline](docs/refactor/VERIFICATION_BASELINE.md)

Preserve expiration tracking by individual purchase batch, automatically updating visual expiration LifeBars and replacement-cycle LifeBars as mandatory first-release features. Do not expand beyond the approved household shopping assistant scope. Preserve optional quantities/dates, evidence distinctions and the Free basic sharing/collaboration floor specified in the scope. AI interprets intent; deterministic application logic validates and executes operations.

If documents appear inconsistent, report the specific conflict; do not silently broaden product scope. Historical audit/verification reports describe their recorded commit and environment, not current runtime proof.

## Completion and evidence

- Do not use protocols, configuration entries, mocks, UI placeholders or placeholder implementations to claim feature completion.
- Never report unexecuted tests as passing. Distinguish static checks, syntax parsing, compilation, unit-test execution, Simulator testing and physical-device testing. Record commands, exact revisions, outcomes and environment limitations.
- Create an independent Git commit for each completed task. Review the diff and staged file list; commit only the assigned work. Preserve credentials, household data and private information outside published documentation.
- Update [DEV_REPORT.md](DEV_REPORT.md) and [PROJECT_STATUS.md](PROJECT_STATUS.md) after each task. State changes, verification actually performed, unresolved risks and the stop condition. Distinguish the committed pre-push report from post-push verification evidence.
- [REVIEW_REPORT.md](REVIEW_REPORT.md) is reserved for independent review and acceptance feedback. The implementation agent must not self-approve or invent reviewer findings.
- At completion stop, report results and wait for explicit acceptance. A successful check, commit or push never authorizes the next task.
