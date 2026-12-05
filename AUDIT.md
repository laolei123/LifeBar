# Phase 1.5 audit findings

Baseline inspected: Phase 1 commit `3f2357f` on `main`. Existing SwiftUI/SwiftData/App Group/transaction/history/Undo and 21 test scenarios were retained. Later feature branches were not overwritten.

| Finding | Change |
| --- | --- |
| Mandatory date/cycle/category forced precise countdowns | Name-only init and grouped optional lifecycle data; unknown progress remains absent |
| Only expiry/cycle and Food/Gear assumptions | Four lifecycle kinds; independent extensible categories/custom labels; legacy Gear compatibility |
| No provenance or uncertainty | Sourced values, verification rules, multiple labeled/civil dates and ranges; AI cannot claim verification |
| Catalog durations/prices treated as purchased-product facts | Retain reference catalog, create unknown lifecycle/price; sensitive products use product instructions |
| Freeze/thaw extended expiry and moved creation | Separate storage events; preserve dates; frozen progress suppressed and reached Use By warning retained |
| Opening replaced dates/start | Record actual opening separately; applicable guidance interface, no universal extension/countdown |
| Quantity/usage and incomplete transitions absent | Partial consumption/calibration/replenishment/usage/routine operations; unknowns do not block actual event recording |
| Queries occupied Undo | Read-only path has no log/sequence; legacy Query entries skipped |
| One operation/item per transaction | Atomic multi-command batches, one durable Undo, whole-batch conflict checks and request receipts |
| Snapshot bytes duplicated images | Content-addressed external assets and hash references in new logs; old log bytes preserved |
| No consumption learning | Local weighted periods/calibration estimates, variation/outlier handling, comparable package sizes, habit reset |
| Unvalidated input could overwrite evidence | Common typed input, confirmed bulk actions, provenance trust boundary, metadata patches preserving dates |
| No interruption recovery | Atomic protected local draft files, save-before-request, durable replay protection |
| Preliminary fixed paywall limits in core | Remove hard local limits; optional entitlement policy and usage observations |
| Lowest HP demo default | Alphabetical minimal demo, neutral unknowns, no default numeric countdown or warning animation |
| No explicit migration strategy | Additive columns/entities, idempotent adapter, old-log equivalence and frozen Phase 1 disk fixtures |
| Future integrations mixed with core promises | Explicit four-theme/reminder/input/system interfaces; implemented/prepared/unimplemented status documented |

Static verification passed; iOS compilation, XCTest execution, real migration, persistence behavior, performance and accessibility remain unverified. Full details and release gates: [verification](docs/VERIFICATION.md), [migration](docs/MIGRATION.md), [architecture](docs/ARCHITECTURE.md). No production-readiness claim is made from static validation.
