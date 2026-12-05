# MVP data model

The SwiftData entity set stays unchanged: `TrackedItem`, `OperationLog`, `ItemImageAsset`, `LifecycleHistoryEvent`. App Group and store name are unchanged. The refactor adds no new SQLite columns or entities.

`PrimaryLifecycleType` is the only selectable engine vocabulary: Expiry / Cycle. Optional timing supports known dates, original printed labels, estimates/windows, after-opening periods and no known date. Categories remain independent and optional. One item exposes one primary time-based LifeBar.

Existing `LifecycleRecord` format v2 remains readable. New members are optional: completion observation, last-seen date, after-opening days, recurring reminder, opt-in completion-history estimates and a small completion-date cache. Codable's optional decoding accepts old JSON without those keys. Unsupported versions/corrupt data still produce an error rather than an empty replacement.

A `CompletionObservation` separates when the app recorded a change from an optional actual completion date. `usedUp` and `noLongerPresent` are different outcomes. “Old groceries are gone” records absence; it does not prove consumption, waste, a historical date or saved money. Presence confirmation records `lastSeenAt` and never changes expiry/opening/cycle dates.

Original manufacturer/printed dates are preserved as individual evidence-bearing labels. User reminders and estimated windows remain separate. The manual editor reads original dates but only changes its own recommended-date entry; a name-only correction preserves original estimate/interval provenance and time zone.

Quantity/measurement/usage fields remain in stored v2 records and snapshots for compatibility. They are not exposed in MVP forms, new input or progress. The MVP facade rejects new quantitative records and changes to existing counters; it permits editing names/timing while preserving legacy metrics. Old low-level service commands remain compatibility APIs.

Image bytes are still deduplicated by SHA-256; logs reference assets, old bytes remain readable, and no history/asset pruning deletes data needed by Undo. History is append-only, so database size is not bounded. The existing full-inventory readback and grouped JSON filtering remain O(n); profile real usage before adding indexing or complex caches.
