# Implementation roadmap

Historical Phase 0 task decomposition; its original **none started** statement is not current implementation status. The owner assigned Voice V1/V2 and then MVP-first work. Current authority/status is CURRENT_TASK.md and PROJECT_STATUS.md. The smaller [MVP delivery sequence](../voice/mvp/MVP_DELIVERY_PLAN.md) governs the latest assignment; do not automatically execute this whole historical roadmap. Tasks 00A–00C resolve evidence gaps before feature development. Each subsequent task belongs on a new isolated branch with a small reviewable diff; do not merge preserved feature branches wholesale. A failing baseline becomes its own scoped fix, not permission for broad refactoring.

## Phase 0B clarification — mandatory release requirements

Phase 0B created a fresh remote clone and verified the unchanged baseline, not previously unpushed user work. See [reconciliation](PHASE_00B_RECONCILIATION.md). No task below is started by this documentation commit; roadmap task labels 00B/00C are future verification work and are distinct from the completed repository-preparation phase.

The first release must preserve expiration tracking per individual purchase batch, expiration date entry through voice/photos/manual input, automatically updating visual expiration LifeBars and replacement-cycle LifeBars for recurring household consumables. Free includes basic shopping-list sharing and browser-based family collaboration through web links. Pro must provide a higher verified AI recognition allowance. Date/quantity optionality and confirmed/estimated/unknown/outdated distinctions are acceptance gates, not optional polish. Voice-first shopping, photo-assisted input, lightweight inventory, replenishment, lists, list download/share/print, data/history and durable Undo remain required. Tasks 01D, 03A, 04B, 06A, 06B and 07C explicitly cover these gates.

## 00A — Reconcile authoritative repository

- **Objective:** Reconcile authoritative repository.
- **Dependencies:** None.
- **Allowed scope:** Read-only repository inspection and documentation.
- **Files/modules:** Git metadata; docs/refactor/*.md.
- **Required implementation/work:** Locate the actual local checkout; capture branch/HEAD/status including staged/untracked files, refs and graph; compare with pinned remote heads without switching or discarding user work.
- **Acceptance criteria:** Authoritative baseline recorded; every local-only delta accounted for; safe isolated future branch strategy documented.
- **Required tests:** git status/branch/log/merge-base/diff; confirm no existing file changed.
- **Explicit exclusions:** No reset, merge, cherry-pick, checkout over edits or feature work.

## 00B — Establish Mac runtime baseline

- **Objective:** Establish Mac runtime baseline.
- **Dependencies:** 00A.
- **Allowed scope:** Verification; defect findings only in this task.
- **Files/modules:** project.yml; LifeBarTests; existing verification scripts.
- **Required implementation/work:** Run XcodeGen/build/XCTest and existing static scripts at selected head; retain xcresult and exact environment/commit. Exercise app launch and persistence in Simulator.
- **Acceptance criteria:** Build/test outcomes truthfully recorded; failures become separately scoped fixes; no runtime claims inferred from static checks.
- **Required tests:** README Mac commands; full existing XCTest suite; Simulator launch/relaunch; physical Speech and App Group smoke plan.
- **Explicit exclusions:** No new product behavior, broad cleanup or opportunistic integration.

## 00C — Capture branch-store compatibility fixtures

- **Objective:** Capture branch-store compatibility fixtures.
- **Dependencies:** 00A, 00B.
- **Allowed scope:** Test fixtures and migration characterization.
- **Files/modules:** LifeBarTests/PersistenceMigrationTests.swift; isolated fixtures; docs/refactor/DATA_MIGRATION_PLAN.md.
- **Required implementation/work:** Generate backed-up stores from main/phase2/phase3B/phase4/universal/MVP; inventory all fields/log payloads/assets.
- **Acceptance criteria:** Each supported origin has immutable provenance and invariant report; loss risks reproduced without modifying user stores.
- **Required tests:** Disk open/reopen, old Undo, partial-history metadata, image hashes and corrupt/future JSON.
- **Explicit exclusions:** No destructive migration or schema changes.

## 01A — Specify shopping and stock contracts

- **Objective:** Specify shopping and stock contracts.
- **Dependencies:** 00B, 00C.
- **Allowed scope:** Pure value types and unit tests.
- **Files/modules:** Shared/Input; proposed Shared/Shopping and Shared/Inventory value modules.
- **Required implementation/work:** Define product vs batch vs list IDs, optional units/amounts, qualitative observations/freshness, versioned intent and command schemas.
- **Acceptance criteria:** Name-only and unknown cases valid; stale observations cannot be returned as current stock; reset and list replenishment distinct.
- **Required tests:** Finite/range/unit validation; ambiguity; stale timestamps; unknown fields/actions; property cases for optional data.
- **Explicit exclusions:** No SwiftData entities, UI redesign, cloud calls or quantitative usage engine.

## 01B — Approve additive schema and origin decoders

- **Objective:** Approve additive schema and origin decoders.
- **Dependencies:** 01A, 00C.
- **Allowed scope:** Persistence implementation in isolated branch.
- **Files/modules:** Shared/Persistence; Models; migration tests.
- **Required implementation/work:** Implement approved minimal identity/list/observation links and explicit versioned migration preserving all supported branch data.
- **Acceptance criteria:** Every fixture retains IDs/log bytes/assets/dates; repeated migration is unchanged; unknown values stay unknown.
- **Required tests:** All-origin disk migration/reopen; failure rollback; old JSON/enum compatibility and unsupported version handling.
- **Explicit exclusions:** No sync activation, data deletion, product-name merging or downgrade assumptions.

## 01C — Extend atomic transaction and Undo engine

- **Objective:** Extend atomic transaction and Undo engine.
- **Dependencies:** 01B.
- **Allowed scope:** Deterministic commands/history only.
- **Files/modules:** Shared/Services/ItemOperations.swift; Shared/Models/OperationLog.swift; InputApplicationService.
- **Required implementation/work:** Version multi-entity snapshots; validate revisions; save domain mutations, history and receipts once; support conflict-safe whole-batch Undo.
- **Acceptance criteria:** One failure leaves no list/inventory/history partial writes; receipts survive relaunch and Undo; old Undo remains readable.
- **Required tests:** Injected save failure, multi-record conflict, crash before/after save, query-no-history, legacy Undo and replay tests.
- **Explicit exclusions:** No AI execution authority or distributed transactions.

## 01D — Preserve batch expiration and live visual LifeBars

- **Objective:** Preserve mandatory expiration tracking and expiration/replacement-cycle LifeBars in the first release.
- **Dependencies:** 00B, 01C; end-to-end date-ingestion checks after 03A and 04B.
- **Allowed scope:** Lifecycle integration and presentation refresh within existing UI boundaries.
- **Files/modules:** Shared/Lifecycle; Shared/Services; LifeBar/Components/TimeLifeBar.swift; existing manual editor/input adapters; lifecycle/date tests.
- **Required implementation/work:** Retain separate purchase-batch dates, optional expiration and recurring-consumable cycle dates. Route voice/photo/manual dates through common evidence validation. Refresh visual time progress when time advances, on foreground/relaunch and after date corrections; preserve original evidence.
- **Acceptance criteria:** Two batches of the same product retain different dates; each of the three input paths can set/correct an expiration date; expiration and replacement-cycle bars update without a user edit. Unknown dates never create artificial deadlines or stock amounts; estimated/confirmed/outdated labels remain clear.
- **Required tests:** Injected-clock progress, foreground/relaunch refresh, DST/timezone/date-only boundaries, separate-batch expiration, three input paths, opening/storage evidence retention, cycle reset and durable Undo; Simulator/device visual refresh checks.
- **Explicit exclusions:** No stock depletion inferred from elapsed time, mandatory quantities/dates, safety guarantees, UI redesign or optional deferral of these first-release features.

## 02A — Resolve products and aliases locally

- **Objective:** Resolve products and aliases locally.
- **Dependencies:** 01C.
- **Allowed scope:** Identity matching service.
- **Files/modules:** Proposed Shared/Shopping/ProductResolver; Shared/Input.
- **Required implementation/work:** Implement normalized candidate lookup and explicit alias confirmation without collapsing purchase batches.
- **Acceptance criteria:** Duplicate names resolve ambiguously; user-confirmed aliases map consistently; distinct sizes/batches preserved.
- **Required tests:** Unicode/case/diacritic cases, duplicate products, rename/Undo and alias collision.
- **Explicit exclusions:** No external catalog, automatic semantic merging or e-commerce lookup.

## 02B — Implement basic local shopping commands

- **Objective:** Implement basic local shopping commands.
- **Dependencies:** 01C, 02A.
- **Allowed scope:** List domain/service and existing presentation integration.
- **Files/modules:** Proposed Shared/Shopping/ListService; Shared/Input; existing app view boundaries.
- **Required implementation/work:** Add/edit/remove/check shopping rows with optional desired quantity; persist/recover offline through common batch boundary.
- **Acceptance criteria:** Name-only list works offline/relaunch; all mutations undo together; checking does not create stock.
- **Required tests:** List CRUD, optional quantities, duplicate row review, rollback, relaunch and Undo.
- **Explicit exclusions:** No UI redesign, purchases, sharing, cloud or recipes.

## 02C — Implement inventory observation freshness

- **Objective:** Implement inventory observation freshness.
- **Dependencies:** 01C, 02A.
- **Allowed scope:** Lightweight inventory service and projection.
- **Files/modules:** Proposed Shared/Inventory; LifecycleRecord integration; existing inventory views.
- **Required implementation/work:** Store explicit enough/low/out/unknown observations and optional quantities with confirmedAt/source; inject clock and derive stale labels.
- **Acceptance criteria:** Elapsed time cannot imply depletion; product out requires accounting for batches; stale/unknown never shown as confirmed.
- **Required tests:** Clock advance, multiple batches, historical receipt, incompatible units, stale edit and Undo.
- **Explicit exclusions:** No consumption forecasting, mandatory measurements or enterprise stock accounting.

## 02D — Confirm purchases with linked batches

- **Objective:** Confirm purchases with linked batches.
- **Dependencies:** 02B, 02C.
- **Allowed scope:** Purchase service and review integration.
- **Files/modules:** Proposed Shared/Shopping/PurchaseService; ItemOperations; input review.
- **Required implementation/work:** Atomically confirm selected rows, create batch links and receipts; flag likely duplicate independent captures for review.
- **Acceptance criteria:** Same request creates once even after crash/Undo; different legitimate purchases stay separate; nil dates/amounts allowed.
- **Required tests:** Concurrent/replayed confirmation, duplicate receipt+voice, distinct same-day purchases, rollback and linked Undo.
- **Explicit exclusions:** No placing orders, budgets or automatic expiry invention. Strict same-product/specification historical recorded-price comparison is now approved in MVP task M10; this older task does not implement it.

## 02E — Add deterministic replenishment suggestions

- **Objective:** Add deterministic replenishment suggestions.
- **Dependencies:** 02B, 02C, 02D.
- **Allowed scope:** Rules/suggestions only.
- **Files/modules:** Proposed Shared/Shopping/ReplenishmentPolicy; list services.
- **Required implementation/work:** Evaluate confirmed low/out or opt-in comparable threshold, deduplicate pending suggestions/rows, accept through batch operations.
- **Acceptance criteria:** Stale stock requests a check; repeated evaluation creates no duplicate; manual rows not overwritten.
- **Required tests:** Rule enable/disable, stale/unknown, multiple batches, existing rows, repeated trigger and Undo.
- **Explicit exclusions:** No forecasting, automatic ordering or forced auto-add.

## 03A — Adapt voice and structured intent handling

- **Objective:** Adapt voice and structured intent handling.
- **Dependencies:** 02B, 02C, 02D.
- **Allowed scope:** Input adapters and contract validation.
- **Files/modules:** Shared/Input; LifeBar/Features/Voice; WorkerDTO adapter later.
- **Required implementation/work:** Extend local fallback for bounded shopping commands and introduce versioned cloud-proposal mapping; route all accepted intents through one batch.
- **Acceptance criteria:** Mixed list/stock/purchase command is atomic; voice can enter/correct a selected batch expiration date with evidence/ambiguity review; unknown/ambiguous clause applies nothing; editable text survives failure.
- **Required tests:** Malformed/oversized/forged evidence, missing IDs, ambiguous names, stale revisions; device Speech denial/interruption/offline.
- **Explicit exclusions:** No arbitrary-language claim for regex parser, model-owned mutations or provider integration yet.

## 03B — Adapt Worker contract in isolation

- **Objective:** Adapt Worker contract in isolation.
- **Dependencies:** 01A, 03A.
- **Allowed scope:** Backend schema/provider/auth/quota source and tests.
- **Files/modules:** worker/src and worker/test selected from phase4/Gemini fix.
- **Required implementation/work:** Add versioned shopping proposal schema; keep exact-byte verification, bounds, failover, quota reservation and untrusted evidence handling.
- **Acceptance criteria:** Contract matches iOS fixtures; invalid output fails closed; mock suite/typecheck pass; no semantic execution server-side.
- **Required tests:** All existing Worker tests plus schema cross-field, injection/forged tier, concurrent quota and client-contract fixtures.
- **Explicit exclusions:** No deployment, new verifier service, new provider or household account assumption.

## 03C — Connect AI transport after trust readiness

- **Objective:** Connect AI transport after trust readiness.
- **Dependencies:** 03B; separately approved verifier readiness.
- **Allowed scope:** Existing API/auth adapter integration.
- **Files/modules:** LifeBar/Services/API; Shared/Input/InputCoordinator; AIEnvironment.
- **Required implementation/work:** Adapt HTTPS client to new envelope; implement request correlation, explicit retry and draft recovery; verify real auth in approved staging.
- **Acceptance criteria:** Only verified requests consume quota; unavailable service preserves local workflow; no duplicate application after uncertain response.
- **Required tests:** Mock HTTP/error/timeout/cancellation and staging App Attest/body binding/replay on provisioned device.
- **Explicit exclusions:** No bypass credentials, production deployment, new service integration without separate authorization.

## 04A — Adapt native camera and OCR

- **Objective:** Adapt native camera and OCR.
- **Dependencies:** 01C, 03A.
- **Allowed scope:** Capture hardware/image processing extraction.
- **Files/modules:** Features/Capture/CameraController.swift and ImageProcessor.swift.
- **Required implementation/work:** Extract native pipeline and local review evidence without old required quantity/date assumptions.
- **Acceptance criteria:** Name-only draft survives denied/offline/cloud error; original image and OCR date source preserved.
- **Required tests:** Orientation/size/OCR ambiguity; camera rapid shots/permissions/background on physical device.
- **Explicit exclusions:** No automatic trusted label claims or inventory write from OCR alone.

## 04B — Adapt receipt/photo review and confirmation

- **Objective:** Adapt receipt/photo review and confirmation.
- **Dependencies:** 04A, 02D, 03C.
- **Allowed scope:** Capture draft and proposal adapter.
- **Files/modules:** CaptureSessionModel; ReviewRowEditor; DraftStore; input bridge.
- **Required implementation/work:** Map recognized products to reviewable purchase proposals; make confirm-all one transaction; flag probable duplicate captures.
- **Acceptance criteria:** Photo-assisted review can enter/correct a selected batch expiration date with original label evidence; purchase date is never expiry; quantities/dates remain optional; receipt retries cannot duplicate; all rows have recoverable evidence.
- **Required tests:** Interrupted capture/commit, multiple receipts, repeated lines, wrong date association, optional fields and whole-batch Undo.
- **Explicit exclusions:** No budgeting, recipe interpretation or raw receipt upload outside explicit recognition flow.

## 05A — Deliver lifecycle reminders

- **Objective:** Deliver lifecycle reminders.
- **Dependencies:** 00B, 01C.
- **Allowed scope:** Existing planning + system delivery adapter.
- **Files/modules:** Shared/Reminders; LifeBar/Services/Notifications.
- **Required implementation/work:** Adapt scheduler to MVP ReminderPolicy; avoid duplicate DigestPlan types; retain optional dates and grouped calm delivery.
- **Acceptance criteria:** No unknown-date deadline invented; permissions/quiet hours/snooze/dedup and tap routing behave correctly.
- **Required tests:** Pure calendar/DST tests plus UNUserNotificationCenter permission/delivery/tap device tests.
- **Explicit exclusions:** No meal advice, stock depletion inferred from expiration or new warning dashboard.

## 05B — Adapt widget projections and action queue

- **Objective:** Adapt widget projections and action queue.
- **Dependencies:** 05A, 02B.
- **Allowed scope:** Lightweight DTO/queue integration.
- **Files/modules:** Shared/WidgetBridge; LifeBarWidget; WidgetProjection.
- **Required implementation/work:** Version snapshot for shopping/optional dates/freshness/four themes; execute queued actions through main writer.
- **Acceptance criteria:** Widget never opens/writes SwiftData; stale actions fail safely; queue replay idempotent.
- **Required tests:** File atomicity, unavailable App Group, multiple queued actions, stale revisions, timeline refresh on device.
- **Explicit exclusions:** No direct extension DB writes, AI calls or second stock engine.

## 06A — Export, share and print local lists

- **Objective:** Export, share and print local lists.
- **Dependencies:** 02B.
- **Allowed scope:** Immutable list export/rendering adapters.
- **Files/modules:** Proposed list export module; system share/print sheet boundaries.
- **Required implementation/work:** Generate plain text and downloadable printable document from a consistent selected-list snapshot; system share/print integration.
- **Acceptance criteria:** Output matches selected rows/optional quantities and Unicode; exporting does not change inventory; private fields excluded.
- **Required tests:** Text/PDF content fixtures; print layout pagination/accessibility and device share/save/print smoke.
- **Explicit exclusions:** No social feed, share-card savings claims, cloud links or e-commerce.

## 06B — Enforce Free/Pro capabilities

- **Objective:** Enforce Free/Pro capabilities.
- **Dependencies:** 01C; approved tier table.
- **Allowed scope:** Entitlement policy and StoreKit adapter.
- **Files/modules:** Proposed Shared/Entitlements; API quota/auth adapters.
- **Required implementation/work:** Implement verified entitlement lifecycle/cache/restore and deterministic operation gates; preserve local data on downgrade.
- **Acceptance criteria:** Free basic list sharing and web-link collaboration work without a Pro entitlement; expiration and both LifeBars remain available. Pro has a measurably higher verified AI allowance; client flags cannot grant server Pro; expired/revoked/unknown cases consistent; Undo/read/export remain available.
- **Required tests:** Free web-link share/edit flow without subscription; distinct Free/Pro AI caps; StoreKit test config, restore/renew/revoke/offline grace, quota exhaustion/concurrency and downgrade retention.
- **Explicit exclusions:** No invented pricing, deletion on downgrade or shared secret as entitlement.

## 07A — Validate optional sync and family permission design

- **Objective:** Validate optional sync and family permission design.
- **Dependencies:** 02B, 01C, 06B.
- **Allowed scope:** Isolated feasibility prototype and protocol tests.
- **Files/modules:** Proposed sync adapter; docs; test-only shared-list fixtures.
- **Required implementation/work:** Choose provider only after proving identity/invites/ACL/revocation/outbox/conflict semantics; scope shared data explicitly.
- **Acceptance criteria:** Documented owner/editor/viewer matrix and failed/offline revocation behavior; no private inventory disclosure.
- **Required tests:** Two-user unauthorized operations, replay/retry, concurrent list edits/purchases, invite expiry and revoke while offline.
- **Explicit exclusions:** No production synchronization, automatic CloudKit switch or enterprise tenant system.

## 07B — Implement approved shared-list synchronization

- **Objective:** Implement approved shared-list synchronization.
- **Dependencies:** 07A; explicit next-phase approval.
- **Allowed scope:** Selected shared-list sync boundary.
- **Files/modules:** Sync adapter/outbox/inbox; list service; membership integration.
- **Required implementation/work:** Implement protocol proven in 07A with idempotent local outbox and server authorization; recover rejected edits as drafts.
- **Acceptance criteria:** Local offline work survives network failure; convergent authorized operations; revocation enforced remotely; conflicting purchase requires resolution.
- **Required tests:** Multi-device offline/reconnect, duplicate delivery, permission downgrade/revoke, owner handoff and compensating Undo.
- **Explicit exclusions:** No social networking, implicit sharing of personal inventory or raw capture assets.

## 07C — Free family collaboration through web links

- **Objective:** Provide basic shopping-list sharing and browser-based family collaboration to Free users.
- **Dependencies:** 06A, 06B, 07A, 07B; separately approved hosting/provider choice.
- **Allowed scope:** Minimal shared-list web client and scoped link authorization; implementation requires a separate approval after Phase 0B.
- **Files/modules:** Proposed shared-list web client/link service; approved sync adapter; membership/list permissions; share UI integration.
- **Required implementation/work:** Create owner-controlled read/edit links that work in a web browser, with explicit scope, revocation and expiry policy; synchronize authorized list edits and handle conflicts/retries; enforce Free access to basic collaboration.
- **Acceptance criteria:** A Free owner shares a list; an invited family member opens it in a browser and performs permitted edits without purchasing Pro. Viewer links cannot edit; revoked/expired links cannot read/write remotely; private inventory and other lists are inaccessible. Pro improves AI allowance rather than gating basic sharing.
- **Required tests:** Two-browser/device collaboration, Free/no-Pro entitlement, read/edit authorization, link tampering/guessing, revocation/expiry/offline reconnect, duplicate delivery and concurrent edits; download/share/print remains available and consistent.
- **Explicit exclusions:** No social feed, public household discovery, e-commerce, general website redesign or automatic exposure of private inventory/images.

## Release gate

Do not release without mandatory per-batch expiration, voice/photo/manual date entry, automatically updating expiration LifeBars, recurring-consumable replacement-cycle LifeBars, Free basic web-link sharing/collaboration and a tested meaningful Free/Pro AI allowance difference. Optional quantities/dates and preservation of user data/history/Undo apply throughout. After individual tasks, run full regression/build/XCTest, all supported-origin disk migration tests, physical capture/Speech/App Attest/notification/widget tests, accessibility across four themes and multi-device permission tests. Report exact commits, environments and artifacts. Static contract checks cannot substitute for these gates. Unsupported or unexecuted paths remain explicitly unverified. Phase 0 stops at documents and does not authorize any task above.
