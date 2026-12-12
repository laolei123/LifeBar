# Project status

Updated: 2026-12-12 UTC. **MVP-first M01 benchmark preparation completed; real API/model selection blocked on secure credentials/model/pricing; USD 10 total approved; entry disabled.**

## Phase status

| Phase | Status | Evidence and remaining gate |
| --- | --- | --- |
| Phase 0A | Completed, subject to independent document review | Seven audit/planning documents under docs/refactor; original audit was remote-snapshot-only |
| Phase 0B | Completed; prior remote synchronization verified | Fresh clone and baseline preparation in commit bb2d00ccbd243ae34488e5fc7b71dc2cec1544d0; reconciliation report below |
| Phase 0B.1 | Synchronization completed on 2026-12-07; acceptance pending | Remote/local hash equality verified at 3217d6a817182264759d09846f69fc538b81b428; no new push in the voice task |
| Voice V1 (2026-12-10) | Acceptance REJECTED; preserved as historical evidence | Exposed old heldout is known data, not independent V2 acceptance |
| Voice First V2 | Source integration prepared; real API acceptance still BLOCKED | Historical source candidate f0ddec1; no real semantic calls; see docs/voice/v2/LIVE_API_REPORT.md |
| MVP-first M01 (current assignment) | Paired 300-case runner, durable shared budget and fixtures prepared; paid execution BLOCKED | USD 10 total approved. 38 new local tests + 108 Worker + 20 reducer tests pass; API attempts 0. Keys/model IDs/current rates missing. See docs/voice/mvp/VERIFICATION.md |
| Phase 0C | Pending Mac compilation, testing and disk-migration verification | Not started or authorized by synchronization |
| Phase 1 roadmap | Not accepted as complete | Owner authorized targeted voice implementation on 2026-12-10; this does not establish completion of earlier Mac/migration gates or any roadmap phase |

## Repository and coordination

- Repository: https://github.com/laolei123/LifeBar
- Development branch: `feat/household-shopping-assistant`; main is not a publication target for this task.
- Verified source baseline: `90fb468e1ae5e39c4345c5c35ad1619c32a577a0` on refactor/mvp-simplification.
- Working directory: `/workspace/LifeBar`, created as a fresh remote clone. Previously unpushed work on another machine remains unverified.
- GitHub files coordinate owner assignments, planning/review assistance and implementation reports. [CURRENT_TASK.md](CURRENT_TASK.md) contains the only assignment; [REVIEW_REPORT.md](REVIEW_REPORT.md) records independent feedback, not self-acceptance.
- Last verified remote synchronization was at 3217d6a817182264759d09846f69fc538b81b428 on 2026-12-07. This voice candidate is local only; no new push is authorized.

## Planning references

[Scope](docs/refactor/PRODUCT_SCOPE.md), [architecture](docs/refactor/ARCHITECTURE_PROPOSAL.md), [migration](docs/refactor/DATA_MIGRATION_PLAN.md), [roadmap](docs/refactor/IMPLEMENTATION_ROADMAP.md), [Phase 0B reconciliation](docs/refactor/PHASE_00B_RECONCILIATION.md) and [historical verification baseline](docs/refactor/VERIFICATION_BASELINE.md) remain authoritative planning/evidence references. Roadmap task labels are not automatic phase assignments.

## Known limitations and blockers

- Linux environment has no Xcode/xcodebuild, XcodeGen, Swift compiler or xcrun/iOS Simulator. Mac/device compilation and runtime gates remain open.
- Portable JS unit tests and corpus/SQLite checks were executed in the voice task; no iOS compilation, Swift XCTest, Simulator/device or actual SwiftData disk-migration test ran. See DEV_REPORT.md for measured failures.
- Tree-sitter 0.27.0/tree-sitter-swift 0.7.4 were installed in /tmp for the voice task; grammar and static migration-contract scripts now pass. These do not prove runtime migration. Worker unit tests and TypeScript checking were executed; live service/authentication/deployment behavior remains unverified.
- Branch-specific disk migration fixtures and hardware Speech/camera/App Attest/widget/notification behavior remain unverified.
- Original-machine unpushed work is outside this checkout's evidence boundary. Fresh cloning does not reconcile it.
- Independent document review and explicit owner acceptance remain pending. Final numeric tier policy and web hosting configuration remain decisions. Latest MVP assignment authorizes bounded delivery, but current paid validation is blocked and no service deployment has occurred.

Next action: configure secure server keys, discover compatible candidate IDs and verify official rates; run the paired 300-case comparison within the already approved USD 10 total. Preserve its ledger and do not run older extra-budget single/fallback commands. These measurements remain blocked; no model is selected. Then adjudicate errors, use the bounded MVP delivery plan and obtain fresh independent acceptance after freeze. Do not enable the new entry or release the additive schema until corpus safety and Mac/device/disk-migration gates pass. No automatic next task is authorized.

Current voice evidence: [report](docs/voice/VOICE_TEST_REPORT.md), [all failures](docs/voice/FAILURES.md), [integration and assumptions](docs/voice/README.md). Existing expiration tracking and automatically updating expiration/replacement LifeBars remain mandatory, per PRODUCT_SCOPE.md.

Current V2 evidence: [actual API/model/cost blockers](docs/voice/v2/LIVE_API_REPORT.md), [annotation audit](docs/voice/v2/ANNOTATION_AUDIT.md), [independent acceptance requirements](docs/voice/v2/INDEPENDENT_ACCEPTANCE_SPEC.md). Provider/model defaults from legacy branches are not measured V2 winners. Old model/data/history/Undo and Feature Flag remain preserved; no release or push.

Current MVP assignment: [scope](docs/refactor/PRODUCT_SCOPE.md), [small delivery tasks](docs/voice/mvp/MVP_DELIVERY_PLAN.md), [real API preflight](docs/voice/mvp/API_STATUS.json). Recorded historical prices and actual recorded monthly/yearly purchase totals are approved; budgeting/e-commerce remain excluded. Purchases currently create stock in the reducer: history-only/list-only handling is a known unfinished task, not a completed feature. All Swift/business source and feature flag were preserved in M01 preparation. No Phase 0C/Mac result or store migration success is inferred from portable tests.
