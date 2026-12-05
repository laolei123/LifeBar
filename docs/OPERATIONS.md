# Operation engine and history

`ItemOperations` is `@MainActor`; model objects stay within the writer. Value snapshots may cross concurrency boundaries. One synchronous `executeBatch` uses one context with autosave disabled, validates every final item, saves the log/facts/assets together, and rolls back on any pre-save failure. The original `execute` wraps a one-command batch.

| User intent | Command |
| --- | --- |
| Single/batch create or edit | `add`, `update` within `executeBatch` |
| Partial use or quantity adjustment | `partialConsume`, `adjustQuantity` |
| Complete use / discard | `consume`, `discard` |
| Open / move / freeze / thaw | `open`, `storage`, `freeze` |
| Record distance/hours/count | `accumulateUsage` |
| Estimate/calibrate remaining | `calibrate` |
| Refill / buy another of the same record | `replenish` |
| Complete/reset a routine | `reset` |
| Correct category/custom category | `category` |
| Reset learned habits | `resetPrediction` |
| Explicit compatible merge | `merge(...confirmed: true)` |
| Read inventory | `query` (no mutation/log/Undo entry) |

Missing data does not prevent saving a name or actual event. Partial use with unknown remaining quantity records the amount used without inventing a starting total. A known upper bound rejects an impossible deduction. Zero remaining from partial use does **not** auto-resolve/delete an item. Calibration can be approximate or measured and need not know the original total. Usage increments do not establish a previously unknown lifetime baseline. Completing a routine records completion even when its next interval is unknown.

Existing lifecycle types are not silently reclassified by an unrelated action. An explicit quantity/usage/routine intent may establish a previously unknown type. Replenishment reactivates a consumption record without changing its UUID/creation date, retains completion history, and computes a local estimate after sufficient observations. Separate Add commands always create separate batches, even for identical names/barcodes. Duplicate candidates inform review only; no auto-merge occurs. Merge requires explicit confirmation and compatible units, dates, storage and product identifiers; its Undo restores both original IDs.

New logs contain a versioned list of item changes, referencing deduplicated image IDs. Full item snapshots preserve grouped details/revision; a revision comparison rejects stale full-record edits. Each mutation batch advances revisions once per affected existing item. The log sequence is monotonic independently of wall-clock timestamps. Mutations reject invalid/backwards event chronology. No redo is implemented.

Undo selects the newest outstanding mutation log, refreshes the context, checks all current items against all expected after snapshots, then restores/removes/recreates all affected records in one save. An external change to any member rejects the entire Undo. History facts are marked reversed; they are not erased. Old per-item logs and images remain readable. Legacy read-only Query logs never occupy the Undo slot.

Optional request IDs are durable receipts. Replaying an applied input ID is rejected even after Undo; explicitly performing it again needs a new user request ID. Draft cleanup failures cannot replay committed actions. Receipt checking assumes the documented single main-app writer, not uncoordinated extension/database processes.

## Storage and retention

New history contains image hashes, not repeated binary bytes. Equal images across items share one external-storage asset. Existing old log bytes remain intact, so pre-upgrade snapshot duplication is not retroactively rewritten. Assets are retained while durable historical Undo may refer to them; no unsafe garbage collector is enabled. Recent learning caches are bounded while all typed facts and logs remain durable, including reversals. This prevents image multiplication but does not make history size bounded: metadata still grows with operations. Destructive retention/compaction is deliberately deferred until an explicit archive/Undo-window product policy exists. Users' important history is not discarded for space savings.

The legacy API returns the full inventory after a save, preserving Phase 1 callers. This has O(n) readback cost. Storage-growth and large-inventory XTests are provided but not executed here. Measure real workloads before introducing indexing/caching or a changed-items response API.
