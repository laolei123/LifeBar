# Phase 1.5 architecture

## Decisions and boundaries

Start from the existing Phase 1 `main`, not the later UI branches. Preserve native SwiftUI, the SwiftData store name/App Group, stable IDs, durable logs, the existing sample bootstrap and all regression test scenarios. Later UI/capture/widget branches remain available in Git; rebasing them requires the API changes listed below.

The application owns one main-actor writer. SwiftData configurations explicitly disable CloudKit. `ItemOperations` uses a fresh, non-autosaving context per synchronous transaction. Multiple commands save together with one history record. Calculations are pure Foundation value logic; views never perform daily database updates.

The small persisted item retains Phase 1 columns and adds optional `lifecycleData` and `imageAssetID`. Codable grouped records hold product, dates/evidence, storage, consumption, usage and recurrence details. This avoids a large table of sparse fields or four sets of SwiftData child relationships. Trade-off: grouped values are not SQL-queryable; raw category/status/lifecycle columns support coarse filtering, with calculation/filtering in memory. See [model](DATA_MODEL.md).

Separate image assets are SHA-256 addressed. Snapshots store asset IDs. Lifecycle facts are append-only and reversed on Undo, not erased. Recent calibration/completion caches are bounded; the complete facts remain available in history. No automatic history expiry or image garbage collection is enabled.

## Information flow

```text
Manual / photo / OCR / barcode / receipt / lists / voice / NL adapters (future/native implementations)
   -> InputProposal (typed values, evidence, unresolved fields)
   -> InputValidator (trust boundary, target checks, confirmation gates)
   -> ItemOperations.executeBatch (all-or-nothing persistence + one Undo)
   -> LifecycleEngine + ReminderPolicy + theme-independent presentation
```

`InputApplicationService` saves drafts before cloud work, keeps them on offline/validation failures, and removes them after successful application. Request IDs are persisted in operation receipts, including after Undo, preventing recovered drafts from applying twice. Cleanup failures return `draftCleanupPending`; they do not misreport a committed transaction as failed. Read-only query proposals do not create receipts or Undo entries.

`IntelligentInputProvider` is interchangeable. `InputCoordinator` has bounded attempts, cooperative cancellation/timeouts, provider fallback after validation failure, duplicate suppression and a per-session request budget. Sensitive requests require explicit consent. Real network transport, authentication/App Attest, server quotas and dollar-cost telemetry are future integrations. Providers must honor task cancellation; the timeout cannot forcibly terminate a non-cooperative implementation. No real credentials or fixed client secret are shipped.

## Product and accessibility

The demo is alphabetical, with neutral unknown labels, optional progress and no countdown percentages by default. It does not claim that everything is safe or handled when important date evidence needs confirmation. Use-by warnings remain visible even for frozen items. Consumption and maintenance completion are neutral/positive events.

`LifeBarTheme` and persisted `ThemeManager` select Minimal, 8-Bit, Bloom or Paws; `ThemeTokens` define presentation differences. Data, operations and navigation are shared. Full theme rendering is intentionally deferred. Production views must use Dynamic Type, meaningful VoiceOver descriptions, tested contrast and Reduce Motion; token definitions alone do not establish accessibility conformance. No pulse/flashing/streak/guilt mechanics exist in this baseline.

`ReminderPolicy` plans one grouped digest, lead times based on the earliest estimate, quiet hours, snoozes and stable deduplication keys. Preferences default disabled. Authorization, delivery, persisted delivery keys and interactive notification actions are not wired. System-action request values are prepared; widgets, App Intents, Siri, Shortcuts, Action Button and share extensions are not enabled. Future extensions must submit validated, idempotent requests to the single writer; they must not independently write the SwiftData store until cross-process coordination is implemented and tested.

## API changes for later branches

- Use `lifecycleRecord()` / `assessment(at:calendar:)`, not the legacy `expiryDate`/`cycleDays` columns.
- `lifeBarType`, `hpPercentage` and `remainingDays` are optional. Unknown is not 0%.
- Category no longer selects a lifecycle. Legacy `gear` displays as Household while its raw value stays readable in old logs.
- Preset creation no longer applies catalog duration hints. Opening/freeze/thaw never move a printed date.
- Query never logs. One Undo reverses a whole mutation batch, including any accompanying queries.
- `createdAt` is retained on opening/completion; recurring anchors are separate.
- Read image bytes via `ItemImageAsset` references; do not expect bytes in new snapshots.
- Entitlement limits are optional configuration. There is no hard local free-tier gate.

## Next priorities

1. Run the Mac release gates, especially real Phase 1 disk migration and persistent Undo; fix any SDK/macro/isolation issues.
2. Integrate later branches incrementally against these optional/evidence-aware APIs, retaining their working functionality.
3. Build a calm, accessible shared navigation/input experience; measure end-to-end tasks against Notes and paper before adding complexity.
4. Add native OCR/barcode/date association first, then a reviewed storage dataset and explicit cloud privacy/attestation boundaries.
5. Connect reminder delivery and safe extension snapshot/action queues only after the single-app behavior is verified.
6. Collect actual activation, scan cost and batch usage evidence before finalizing pricing or restrictive quotas.

Acceptance targets (not measured claims): name-only save ~3s, one clear scan 3–5s, ten ordinary groceries ~30s, completion/open/replenish/routine actions one interaction ~1s, calibration ~2s. Measure launch, recognition, correction, confirmations and saving together, with recognition accuracy, interactions, recovery effort and perceived cognitive load. No target has been demonstrated in this Linux task.
