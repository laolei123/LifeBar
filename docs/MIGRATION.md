# MVP simplification migration addendum

The simplified scope does not delete old data, rename SQLite columns or change the SwiftData entity set. New timing/presence/outcome fields inside format-v2 JSON are optional, so older payloads without them decode normally. Raw consumption/usage values and all counters remain stored and included in snapshots/Undo. Projection to one time-based primary LifeBar does not rewrite those records. New MVP item creation rejects retired types/counters; ordinary edits preserve them.

The UI will show a legacy usage record without timing as unknown rather than inventing a replacement date. Legacy records with actual recorded dates retain those dates. An explicit user Cycle reset may change the active kind while retaining all old metrics and before snapshots. No downgrade compatibility with old binaries is claimed for new optional fields/enum values such as local-rule evidence; keep complete backups.

The original Phase 1 migration procedure below remains applicable. None of the disk migration or relaunch behavior has been runtime-verified in Linux.

## Original Phase 1 migration strategy

## Implemented, not runtime-verified

The App Group (`group.com.leisir.lifebar`), store name (`LifeBar`), entity names, item UUIDs and **all Phase 1 persisted item column names/types** are preserved. Additions are optional item `lifecycleData` / `imageAssetID`, optional operation `requestID`, and the image/history entities. XcodeGen source roots stay recursive. No store reset, destructive migration fallback, or automatic data deletion is used.

Opening the persistent container first asks SwiftData to infer the additive schema migration, then runs `Phase15Migration.migrate`. This is an explicit dependency on iOS 17+ SwiftData migration behavior. It is **not proof of successful on-disk migration**; the included old-schema disk fixture and a real Phase 1 store must pass on macOS before release.

Content migration finds only records with absent grouped data. It derives an idempotent v2 record, preserves dates in the legacy columns and labeled record, marks the ambiguous date provenance `legacy / needsConfirmation`, retains legacy cycle anchors as estimates, preserves unopened/frozen information and deduplicates old image bytes. One context/save makes the content pass atomic; errors roll it back and surface a storage failure. Already migrated records are not rewritten. Corrupt/future grouped records throw rather than silently falling back to empty data.

Old dates may have come from a user, a preset, opening logic or the old thaw extension. Phase 1 did not record enough evidence to reconstruct which. **No date is automatically promoted to a printed/verified expiry**, and no previously shifted date is claimed to be the original label. A user can correct it later; original snapshots/log bytes remain available. Legacy `gear` raw categories stay readable and display as Household.

Old operation snapshot JSON remains decodable because new snapshot fields are optional. Old Add/Update/etc. logs keep their bytes and order. Old Query logs are skipped by Undo. Conflict comparison recognizes only the exact deterministic content/image migration as equivalent; genuine edits still conflict. Undo may restore a legacy snapshot with absent grouped data, which the legacy adapter reads and the next launch can migrate again safely.

## Required release procedure

1. Close the old app. Back up the **whole App Group container**, including the SQLite store, WAL/SHM sidecars and external-storage assets together. Do not copy only the main SQLite file while it is open.
2. Keep a copy of the Phase 1 app/source/tag and an untouched database backup. Do not test on the sole user copy.
3. Run all XTests, particularly `testPhaseOneDiskSchemaUpgradePreservesRecordsAndUndo`, frozen/image log compatibility, disk reopen and rollback tests. The fixture's persisted item fields are checked against commit `3f2357f` by the static contract script.
4. Launch the new app against a copied real Phase 1 store with active/consumed/discarded/unopened/frozen/sample records and images. Check IDs/counts/dates, no duplicated assets, review labels and old Undo behavior.
5. Relaunch twice and verify persistence/idempotency. Change theme/record names and ensure migration does not overwrite real corrections.
6. On failure, retain the failed store for diagnosis. Restore the **entire backup** with the old app if necessary; never delete the store or deploy the old binary against a newly upgraded store as an assumed downgrade path.

Known limits: there is no tested downgrade migration, no shipped backup/restore UI, no signed schema checksum matrix across iOS versions, and no runtime proof of inferred migration in this environment. The content pass currently materializes pending rows together; profile large image-heavy stores before release. Later record format versions require an explicit decoder/migrator, not reliance on Codable property defaults.
