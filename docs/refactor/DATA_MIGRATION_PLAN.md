# Data compatibility and migration plan

Design only; no schema/entity/migration code changes performed.

## Existing persistence baseline

MVP Shared/Persistence/SharedModelContainer.swift registers TrackedItem, OperationLog, ItemImageAsset and LifecycleHistoryEvent. Store name LifeBar, App Group group.com.leisir.lifebar, bundle com.leisir.lifebar, cloudKitDatabase .none. Main app is the sole writer. Missing App Group or opening/migration failures surface errors; no silent empty private store is intended.

TrackedItem retains Phase 1 column names/types and UUIDs; lifecycleData and imageAssetID are optional additions. LifecycleRecord is format v2 JSON with evidence/date IDs; unsupported/corrupt grouped records throw. Legacy expiryDate is a nonoptional storage column: for new unknown records it can equal createdAt. It must never be promoted into a real deadline when authoritative grouped data says unknown.

Phase15Migration.migrate fetches only nil lifecycleData, derives legacy/needsConfirmation evidence, preserves dates/frozen state, deduplicates photoData into SHA256-keyed ItemImageAsset and saves once with rollback. This occurs after inferred SwiftData schema migration. No explicit versioned SwiftData SchemaMigrationPlan exists in the inspected baseline.

OperationLog keeps before/after bytes, order, undone and optional requestID. OperationBatch v2 contains item changes. ItemSnapshot preserves lifecycle/image fields. LifecycleHistoryEvent retains reversed facts. These are durable Undo foundations, not a cross-schema or distributed migration guarantee.

## Source compatibility matrix

| Origin | Fields/history to preserve | Current proof / risk |
| --- | --- | --- |
| main 3f2357f1 / worker-only branches | Original item/log fields, raw status/type, dates, photos, old operation snapshots | PersistenceMigrationTests has Phase 1 disk-schema fixture; never executed here |
| phase2 601fa297 | Above plus quantity, storageLocationRaw, dateBasisRaw | Not in MVP persisted item schema; inferred upgrade cannot be assumed lossless |
| phase3B/share/phase4 | Above plus sourceMetadata and OperationLog.resolution/requestID, partial quantity/value history | New MVP decoder may ignore extra JSON keys; re-encoding can discard them; no branch-store migration fixture |
| universal 4d7c2edc | Four models, grouped v2 metrics/evidence/assets/history, revisions | MVP same item/log persisted shapes, optional JSON additions; runtime re-open still unverified |
| MVP 90fb468e | Optional completion/presence/timing fields plus legacy quantities/usage retained inside JSON | Do not rewrite old metrics into current stock; next schema must decode all current records |

The existing contract script compares against main only. Passing that check would not cover phase2/3B/4 stores. Branches may never have shipped, but installed user stores must be inventoried before declaring them unsupported.

## Future additive strategy

1. Reconcile authoritative local code and actual installed store origins. Inventory store/schema metadata and raw enum/JSON versions without modifying source stores.
2. Take a whole-container backup while the old app is closed: SQLite, WAL/SHM and external assets together, plus defaults and relevant draft files. Keep source/binary/version provenance; secrets are not audit artifacts.
3. Build immutable fixtures from main, phase2, phase3B/phase4, universal and MVP. Include nil/corrupt/future JSON, duplicate names, gear/spoiled aliases, photos, frozen/unopened records, old logs, undone receipts and partial-history resolution slices.
4. Specify a versioned additive schema. Prefer optional product/list links and additional records while retaining TrackedItem as the batch compatibility anchor. Do not rename/drop existing entities or repurpose item UUIDs as product IDs.
5. Add explicit branch-origin decoding/mapping. Preserve sourceMetadata/resolution/unknown fields as raw historical evidence where lossless typed mapping is unavailable. Keep old operation bytes unchanged; readers select versioned decoders.
6. Migrate one old item to one batch with the same ID. Do not collapse equal names. Leave product identity unlinked or use distinct provisional identity until the user confirms a match. Preserve image IDs/hash bytes and all date IDs/source precision.
7. Leave new quantities/states/last-confirmed timestamps unknown unless an actual observation supports them. createdAt, active status, estimated quantity/rate or lastSeenAt are insufficient evidence for current “enough”. Preserve old quantity as historical observation with source/time uncertainty.
8. Make migration idempotent and transactional with progress/error reporting. For large stores, choose a tested staged approach with durable checkpoints and readers that handle mixed states; do not partially expose an unsupported schema.
9. Introduce versioned multi-entity operation payloads only with legacy v1/v2 readers and exact snapshot parity tests. Old Undo must not remove new unrelated links/history; reject conflicts safely.
10. Reopen twice, compare invariant reports and exercise old/new Undo. Keep old backup until release validation completes. No downgrade guarantee; restore entire backup with matching old binary rather than opening upgraded data using an older app.

## Invariants and acceptance evidence

- Existing IDs, item/log counts, timestamps, raw enum compatibility, original date labels and source bytes remain accounted for.
- No invented expiration, quantity, stock freshness or original printed-date provenance.
- Legacy gear displays household and spoiled remains readable as discarded without erasing raw history.
- Assets referenced by active items, history or Undo remain readable/hash-identical; no premature garbage collection.
- Failed schema/content migration leaves original recoverable store and clear failure UI; no reset, destructive fallback or sample seeding.
- Receipts remain replay-resistant after migration and after Undo; historical Query records do not occupy Undo.
- Version/unknown-field behavior is explicit, tested and conservative. Unreadable data stays recoverable; it is not silently reset to empty.
- SwiftData disk tests verify actual store opening, not only in-memory Codable round trips; App Group/@Query refresh and external storage require device checks.

## Optional synchronization migration

A later opt-in transition assigns shared-list scope without publishing personal inventory. Backfill global IDs and outbox state idempotently; do not overwrite existing local UUIDs. Validate CloudKit compatibility (including unique attributes) or another provider in an isolated feasibility task before selecting transport. Test invitation/revocation and offline conflicting edits before enabling family sharing. Local migration success does not prove sync safety.

## Rollback and unresolved risks

No downgrade migrator, production backup UI, branch-store fixtures, large-store benchmark or proven SDK compatibility matrix exists. Original Phase 1 may have already shifted expiry dates through thaw/open logic; preserve what is stored as legacy evidence and do not claim reconstruction of the original printed label. Logs may contain supporting snapshots, but absence of evidence cannot be repaired by inference. All disk and device migration gates remain open.
