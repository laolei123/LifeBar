# Verification and remaining implementation

Date: 2026-12-05. Environment: Linux, no macOS/iOS SDK. No `xcodebuild`, `xcodegen`, `swift test` or Simulator command was executed.

## Actual checks

| Command | Actual result |
| --- | --- |
| `python3 scripts/static_audit.py` | PASS: YAML, target/source/scheme references, entitlement IDs and schema inventory; 32 Swift files, 107 XCTest methods |
| `python3 scripts/check_phase15_contracts.py` | PASS: frozen Phase 1 item/log fixture field parity, additive column types, complete snapshot fields, four registered models, preset/query/date/configuration safeguards, unsafe-cast scan |
| `python scripts/check_swift_syntax.py` with tree-sitter 0.27.0 / tree-sitter-swift 0.7.4 | PASS: all 32 Swift files parsed without grammar errors |
| `git diff --check` | PASS: no whitespace errors |

The grammar parser is not the Swift compiler. The source-contract assertions are not behavior tests. No XCTest result or `TEST SUCCEEDED` result exists from this environment.

## XCTest inventory (written, not executed)

| File | Methods | Coverage |
| --- | ---: | --- |
| LifeBarCoreTests.swift | 9 | Original math, thresholds, catalog and sample regressions |
| LifeBarDateTests.swift | 3 | Timestamp bounds, time zones/DST, same-day/zero duration |
| ItemOperationsTests.swift | 9 | Existing six-operation/Undo/rollback/conflict regressions |
| UniversalLifecycleTests.swift | 31 | Four types, unknowns, verification, civil dates, ambiguity, storage applicability, safety, statistical variation/capacity normalization |
| UniversalOperationsTests.swift | 26 | Partial use, calibration, usage, replenishment, batch creation/full updates, atomic rollback/Undo, images/history growth, 1,000 items, progressive information, stale updates |
| InputAndReminderTests.swift | 22 | Input methods/multi-intent, bulk confirmation, trust boundary/patches, offline drafts, duplicate receipts, fallback/timeout/budget, digest/quiet/snooze/dedup, four themes, unconstrained development entitlement |
| PersistenceMigrationTests.swift | 7 | Content migration/idempotency, old/frozen/image log compatibility, disk reopen/image persistence/Undo, actual old-schema upgrade fixture, failure preservation, 10,000-assessment performance measurement |
| **Total** | **107** | **86 additional methods; the 21 original scenarios remain** |

Intentional regression changes: Query no longer consumes Undo; freeze/thaw cannot pause or extend recorded product dates; opening preserves creation/printed dates; generic preset durations/prices do not become actual product facts; sample estimates do not imply exact percentages; category no longer determines lifecycle. Three existing test names were updated to describe the changed freeze/storage semantics. No original scenario was removed to hide a failure.

## Status distinctions

**Implemented and tested:** only the static scripts/configuration/source checks above have been executed. No iOS behavior qualifies as runtime-tested here.

**Implemented but not runtime-tested:** grouped persistence and migration adapter, calculations/validation, atomic operations/batch Undo, image deduplication and event history, local learning, common input validation/application/drafts/provider orchestration, reminder planning, theme persistence/tokens and the adjusted minimal demo.

**Architecturally prepared:** native capture/OCR/barcode/continuous recognition adapters; authoritative food storage provider; shared four-theme rendering contract; local/system reminder action values; entitlement policy; cloud provider boundary. Interfaces and mock tests do not establish working integrations.

**Not implemented on this branch:** production UI/themes and accessibility audit, hardware capture/native OCR/Speech, real cloud HTTP adapters, Worker attestation/entitlement/quota backend, notification authorization/delivery/actions, App Intents/widgets/Siri/Shortcuts/share extension, cross-process queues/writes, subscriptions/paywalls, full FoodKeeper dataset, automatic learning across distinct item IDs, unit conversion, measured performance/product benchmarks, safe history archive/compaction, backup/restore UI. Later feature branches remain preserved; none is silently represented as integrated with v2.

## Release gates and known risks

Run the exact Mac commands in [README](../README.md). Build/type/macro/concurrency issues may still exist despite grammar checks. Test real App Group availability and @Query updates after dedicated-context saves. Launch/relaunch the demo and validate name-only entry, resolved/unknown/estimated presentation, conflict errors and Undo.

The inferred SwiftData additive schema upgrade is the highest-risk unverified step. Pass both the frozen-schema disk fixture and a copied real Phase 1 store on supported iOS versions. Preserve whole-store backups; never reset a failed store. Images and old Undo must survive relaunch. There is no assumed downgrade path.

Learning is deliberately simple. Unknown usage baselines never yield a lifetime percentage; unrecorded partial use widens stale quantity bounds. Learning normalizes known package sizes only in matching units. Distinct-item automatic matching/household-wide habit resets are future work. Extremely uncertain inputs should remain unknown, rather than prompt for every field.

The legacy full-inventory return and JSON metadata filtering have O(n) read costs. Migration currently processes pending rows together. History is append-only, images are retained, and no destructive retention policy exists; database size still grows. The written performance/storage-growth tests must be run and profiled before scale claims.

Provider timeouts depend on cooperative task cancellation. Sensitive-data classification, consent UX, actual request attestation, server quota enforcement and cost accounting are not production features here. The coordinator's session attempt budget is a development policy, not the preliminary 5-scan monthly paywall. Local draft cleanup can leave a recoverable file; receipts prevent replay. Corrupt draft recovery reports an error rather than deleting unreadable files.

Theme tokens do not prove accessibility or a finished four-theme UI. Notification planning does not deliver notifications or execute system actions. Product task-time targets are acceptance targets only, with no measured result yet.
