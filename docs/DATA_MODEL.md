# Data model

| Persisted entity | Responsibility |
| --- | --- |
| `TrackedItem` | Stable UUID, name, legacy scalar columns, optional grouped JSON and image hash |
| `OperationLog` | Ordered durable before/after or versioned batch payload, reversed flag, optional request receipt |
| `ItemImageAsset` | One external-storage binary per SHA-256 hash |
| `LifecycleHistoryEvent` | Typed lifecycle fact, item ID, originating operation ID, reversal state |

## Grouped record v2

`LifecycleRecord` has a format version, revision and last modification timestamp. It contains an optional independent lifecycle type, product details, multiple labeled dates, an estimated date range, opening state/date, storage, consumption, usage and recurrence data. Imported events may be retained in its events array; new operation events live in the separate fact table.

Product details: custom category, brand, product identifier, barcode, size, notes, optional sourced purchase date/price and optional currency. Privacy sensitivity and product-specific safety guidance are separate flags. Name is mandatory; no category, duration, quantity, date, unit, price, image or account is required.

Dates retain individual IDs, printed labels (Best Before / Use By / Sell By / expiry / warranty / purchase / other), optional timestamp or civil date, original ambiguous text and evidence. A date without a resolved interpretation can be saved for confirmation. Estimated windows do not overwrite printed labels.

Consumption: optional sourced initial amount, approximate remaining range, measured quantity, unit, rate range, calibration date, recent calibration cache, period anchor, recent observed completion periods and habit epoch. Recent caches retain at most 20 calibrations / 30 periods when changed through the engine. Complete historical facts remain in the event table. Users do not record daily consumption.

Usage: optional sourced accumulated amount, explicit known-baseline flag, optional sourced reference limit, unit and manufacturer notes. Recording eight kilometers does not prove the total lifetime mileage is eight kilometers. A LifeBar is withheld until a baseline and limit are known.

Recurrence: optional sourced calendar-day interval and sourced last completion, original time zone, optional manufacturer note. Recording a completed routine does not require knowing the next interval. Completion events persist independently.

`Sourced<T>` associates every lifecycle measurement/recommendation with evidence. Observed operation times and typed facts identify when a user correction occurred. Fact payloads retain calibrated ranges, usage deltas, units and observed durations, rather than relying on prose parsing.

## Compatibility

Phase 1 scalar columns retain their names and types to avoid destructive renames. In particular, legacy nonoptional `expiryDate` is **not an authoritative deadline for v2 records**. For a new unknown item its compatibility column equals creation time; its actual record contains no date. Do not display, query or schedule that compatibility value. The engine and new demo use only the grouped record. Similarly a legacy zero price is not a verified free product; v2 price/currency remain absent unless supplied.

Old snapshot JSON omits the new optional members and remains decodable. The v2 batch log stores all affected IDs with before/after snapshots; images are referenced, not copied. Snapshots include every persisted item field, checked by `check_phase15_contracts.py`.

Categories: Uncategorized, Food, Pets, Beauty and Skincare, Household, Automotive, Plants and Gardening, Fitness and Sports, Documents, Electronics, Personal Care, Office Supplies and Custom. Custom category text is optional and correctable. The legacy `gear` raw value is retained for old records/history; its display category is Household. AI classification is a recommendation interface, not a live implemented classifier.

## Validation and scaling

Reject empty names, invalid enum storage, non-finite/negative quantities/prices, reversed ranges, remaining amounts beyond a known initial amount, invalid civil dates/zones, invalid intervals, inconsistent resolution/frozen states and unsubstantiated verification. Revisions reject stale full-record updates. Missing values remain valid.

Grouped metadata favors safe schema evolution and simple local logic over fine-grained SQL filtering. Current mutation APIs return the full inventory to preserve Phase 1 callers, so their readback is O(n). The 1,000-item persistence and 10,000-assessment performance tests are written but unexecuted. Migration currently materializes all pending rows in one atomic context; profile it with large real stores before release. No claims of large-inventory latency or memory performance have been verified.
