# Actual verification and limits

Environment: Linux, 2026-12-05. No `xcodebuild`, `xcodegen`, `swift test`, Simulator or physical-device command was executed.

| Executed check | Result |
| --- | --- |
| `python3 scripts/static_audit.py` | PASS: YAML, target/source/scheme/entitlement references; 42 Swift files, 129 XCTest methods |
| `python3 scripts/check_phase15_contracts.py` | PASS: Phase 1 item/log fixture parity, additive persisted fields, complete snapshots, four registered entities, preset/query/date safeguards |
| `python3 scripts/check_mvp_contracts.py` | PASS: two active time engines, retired commands blocked at input, Speech privacy keys, no duplicate top-level type declarations |
| Grammar parser with tree-sitter 0.27.0 / tree-sitter-swift 0.7.4 | PASS: 42 Swift files |
| `git diff --check` | PASS: whitespace |

Source assertions/grammar parsing are not Swift compilation, macro expansion, actor-isolation verification, database migration testing or XCTest execution. A duplicate type declaration caught during review was removed and a static guard added; this still does not replace compiler verification.

## Tests written, not executed

The original 107 methods remain. Quantitative evaluator regressions explicitly target `LegacyQuantityEngine`; they are compatibility coverage, not active MVP features. The replenishment input test now targets a Cycle reset rather than a quantity refill.

22 new methods in `MVPSimplificationTests` cover the two selectable engines; exclusion of new stock/usage/calibration; retained old metrics; four-item voice creation; mixed completion/opening-yesterday/reset; two-week catch-up without invented dates/utilization; duplicate references; unsupported clauses; opening correction; unknown dates; evidence-preserving manual edits; date-only reminders; opt-in completion-date estimates; manual completion/Undo; old-v2 JSON decoding; time-range progress; and read-only Undo behavior. Total: **129 XCTest methods**.

## Implemented in source, not runtime-verified

Two active time-based engines; uncertainty/date badges; original-date preservation; MVP operation facade; one-tap completion/reset; optional manual date/window editor; shared four-theme home/editor/command views; local English command parsing; reused native on-device Speech; atomic batch review/application/Undo; recoverable text/drafts and receipts; catch-up presence/unknown completion outcomes; optional date-only completion-history estimates; existing persistence, migration, assets and history.

The `project.yml` app/test roots include all new/moved files recursively. Bundle/App Group identifiers are unchanged. Generated Info.plist adds `NSMicrophoneUsageDescription` and `NSSpeechRecognitionUsageDescription`; existing camera purpose text remains. Permission strings do not prove permission/hardware behavior.

## Retained/prepared, not integrated production features

Photo/receipt/camera/OCR and cloud client code remains on `feat/phase3b-ios-ai` (also in the later widget branch). Share cards remain on `feat/fun-share-cards`; widget/notification work remains on `feat/phase4-widgets-notifications`. None was deleted, but those branches have older quantity-centric models/planners and cannot be blindly merged. Current provider/draft/evidence interfaces and pure reminder planning are reusable seams. This branch has no live AI HTTP adapter, photo/receipt screen, delivered notifications, widget extension, shortcuts, active share cards or monthly dashboard.

The four themes share interactions and initial styling; finished artwork/typography/motion/contrast and accessibility checks are pending. No rich social/gamification/analytics/paywall work was added.

## Remaining gates

Run the exact Mac commands in README; resolve any SDK/macro/concurrency errors. Exercise real App Group storage, @Query refresh after dedicated-context saves, old-schema migration, old Undo, images and relaunch. On real devices validate Speech/permission/offline/interruption paths, all themes, Dynamic Type, VoiceOver and task benchmarks in `MVP_ACCEPTANCE.md`.

The local command grammar is deliberately narrow and dictionary-based for a few category suggestions. It is not a substitute for rich language/recognition providers and cannot promise arbitrary utterance handling or ten-item timing. Unsupported references fail with editable text preserved. Date-only “yesterday” opening is recorded as its calendar-day start; the UI does not claim an observed clock time. Future adapters should retain date precision explicitly.

History/old images remain retained and grow with operations; no safe archive/compaction policy is implemented. Full-inventory reads and migration pending-row materialization remain scaling limits. Actual money saved cannot be inferred from item price alone. None of the interaction benchmarks has been measured, and this branch is not release-ready merely because static checks pass.
