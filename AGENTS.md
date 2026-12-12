# LifeBar development rules

These rules apply to the entire repository. All development instructions and technical reports must be written in English.

## Task authority and collaboration

- Execute only the task defined in [CURRENT_TASK.md](CURRENT_TASK.md). A roadmap entry is not an assignment.
- The project owner assigns tasks and accepts completed work. ChatGPT assists with product planning and independent review; Codex implements the assigned task and reports evidence. GitHub is the shared coordination workspace; chat history alone is not persistent project status.
- The owner has authorized continuous V1 delivery across the modules in CURRENT_TASK.md. Proceed between small stages without waiting for per-feature acceptance. Stop only for a major product decision, security risk, destructive migration or additional spending. Independent review and release acceptance remain separate gates.
- Keep each task small, focused and independently testable. If a blocker requires expanding scope, document it and obtain a revised assignment before performing the dependent work.
- Preserve existing functionality, user data, original evidence, stable identifiers, history, durable Undo and repository history. Preserve uncommitted/untracked work; inspect branch, HEAD, remotes and status before changes.
- Do not reset history, force-push, merge into main or delete branches without explicit owner authorization. The owner has authorized continuing normal pushes of completed, safety-reviewed development stages to feat/household-shopping-assistant; do not request this same authorization again.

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
- At each substantive stage report concise actual evidence and synchronize GitHub, then continue within the current continuous-development authorization. A push is not release acceptance or authorization for extra scope/spending.

## Continuous GitHub collaboration — standing owner requirements

- After each substantive feature, fix or development stage, commit and promptly push the complete reviewable result to `origin/feat/household-shopping-assistant`. Do not push every individual file edit.
- Before each push, check source, staged files and pending history for API keys, secrets, private household data and other sensitive content. Never upload them. The repository is public; preserve the approved publication scope.
- Update PROJECT_STATUS.md and DEV_REPORT.md with concise actual changes, executed tests, unfinished work, current problems and the next task. Avoid report/process work that delays implementation.
- After each synchronization, read the remote ref and require its Commit SHA to equal local HEAD. At task completion provide the latest verified SHA and GitHub link.
- If a push fails, state the exact failure and do not claim synchronization succeeded. Do not force-push to resolve conflicts.
- Never merge to main, force-push or delete branches without explicit authorization from the project owner.
- ChatGPT handles product planning, independent source review and acceptance; Codex handles implementation, tests and fixes. Synchronization acceptance is not product acceptance.
- These requirements apply without repeated reminders. Continue through the owner-authorized V1 modules; do not stop merely because a stage was synchronized. Missing API/Mac verification blocks those checks, not independent development. No push authorizes release or added scope.
