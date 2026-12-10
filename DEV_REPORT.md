# Latest development report

Task: owner-assigned voice-first household intent engine (2026-12-10). Starting commit: 3217d6a817182264759d09846f69fc538b81b428 on feat/household-shopping-assistant; initial tree clean.

**Outcome: implementation candidate produced; acceptance REJECTED. The requested general voice-first assistant is not complete.** No independent approval or production readiness is claimed. New entry remains disabled by Config.householdVoiceEnabled=false. Existing lifecycle/manual/legacy voice paths remain available. No push is authorized or performed by this task.

## Changes

Added one shared JS offline interpreter/deterministic reducer, used by portable Node tests and an iOS JavaScriptCore adapter. Extended the existing ItemOperations transaction/Undo boundary for local shopping/context state and observed inventory metadata, with optional persisted metadata and an additive workspace entity. Added a final-transcript voice sheet behind a disabled release gate, preserved legacy review/manual/LifeBar routes, and included the JS resource in the existing XcodeGen target. No separate app/project, cloud service, model credentials or branch merge was introduced. A bounded grammar is not a completed AI service.

Created independent scenario fixtures, SQLite execution assertions, 20 portable safety/transaction tests, five unexecuted host-app XCTest methods, a hash-frozen separate heldout runner and full measurement/failure artifacts. Existing static checks now acknowledge the explicit JS resource and fifth additive entity while preserving original Phase 1 fixture/snapshot checks.

## Actual verification

- JavaScript syntax and 20 portable unit tests passed with test-process isolation disabled; initial isolated runner failed in this environment.
- Configuration/source invariants, additive-schema/snapshot contracts, existing MVP/lifecycle contracts and grammar parsing of 46 Swift files passed. Grammar parsing is not compilation.
- Development: intent 315/330; strict product identity 317/330; quantity/unit outcome 318/330; strict final state/response 314/330; severe flags 0.
- Regression: intent 84/110; strict identity 81/110; quantity/unit 78/110; final state/response 72/110; severe flags 0.
- Heldout: intent 47/110; strict identity 48/110; quantity/unit 49/110; final state/response 30/110; severe flags 8. All three acceptance gates fail and exit 1.
- 138 cases fail at least one measured dimension. Complete failures and initial/expected/actual states are retained; nothing was silently skipped.
- No interpreter changes occurred after the heldout hash freeze. No corpus was supplied as a model prompt. Heldout fixture authoring used scenario specifications after freezing, not hidden utterances as implementation examples; this is not independent human review.
- No Swift compilation, XCTest execution, iOS Simulator/device test, actual ASR accuracy, actual SwiftData disk migration or end-to-end cloud/service test ran. Xcode/XcodeGen/Swift/Simulator remain unavailable.

Detailed definitions, timing exclusions, limitations and all cases: [test report](docs/voice/VOICE_TEST_REPORT.md), [failures](docs/voice/FAILURES.md), [architecture/reproduction notes](docs/voice/README.md). Exact final command results are recorded in docs/voice/verification.json.

## Blocking findings and stop

Heldout reveals compound-name/quantity, pronoun, stock-movement, plan-vs-purchase and unsupported-action errors, including unintended inventory writes. Reminders, real sharing, a reliable general AI adapter and complete contextual semantics are absent. New schema/content and common Undo adapters require Mac compilation, migration/reopen/rollback and real-device tests. The entry flag does not remove the additive schema change; this entire branch must not be shipped until that gate passes.

Keep this candidate disabled. Do not claim task acceptance, start unrelated work, push or deploy. REVIEW_REPORT.md remains reserved for independent review. Future implementation tuning requires fresh blind acceptance data after these now-known heldout failures, plus an approved next assignment.
