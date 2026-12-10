> V1 historical candidate. The current V2 LLM route, unchanged-offline-grammar policy and actual blockers are documented in [V2](v2/README.md). Original heldout is exposed known data, not independent V2 acceptance.

# Household voice engine — development candidate

**Acceptance rejected. This is a gated implementation candidate, not a completed voice-first assistant or a release-ready feature.** See [test report](VOICE_TEST_REPORT.md), [complete failures](FAILURES.md) and machine-readable results. `Config.householdVoiceEnabled` remains false. The existing QuickCommandSheet/manual/lifecycle paths remain available. Do not enable or ship this branch based on source/grammar checks.

## Existing-project integration

`Shared/Voice/HouseholdVoice.js` is one offline English interpreter and deterministic state reducer, shared unchanged by Node and iOS JavaScriptCore. It has no database, filesystem, network or model credentials. It is a bounded grammar, **not a general AI language model**. It does not include corpus IDs/utterances or read test files. No test corpus is embedded in prompts; no live AI provider was added. An external interpreter could supply structured commands through the same reducer in future, but that interoperability is not implemented or claimed here.

`HouseholdVoiceRuntime.swift` loads the bundled static resource and passes values through JSValue calls rather than evaluating user text. `ItemOperations.executeHousehold` reads canonical TrackedItem records and the local workspace, calls the pure engine, validates returned amounts/IDs/record shapes, updates existing item snapshots and shopping/context state and commits a HouseholdV1 operation log in one SwiftData save. Errors roll back. It does not let generated text run SQL or receive a ModelContext.

The additive HouseholdWorkspace entity stores lists, permissions, preferences, conversation context and receipts; current inventory is always reprojected from TrackedItem, not a parallel product database. Optional TrackedItem.householdData preserves observed amounts/specifications without reactivating quantitative LifeBar calculations. Snapshots include that data. Common ItemOperations.undo handles new logs and old logs, compares entire affected after-state/workspace before reversing and retains request receipts after Undo. Old images, UUIDs and lifecycle evidence are not intentionally erased.

The new HouseholdVoiceSheet executes supported low-risk actions from a final transcript, never partial ASR results. It keeps text editable and supports correction/Undo. Speech permissions, text fallback and lifecycle review remain. The new entry is disabled pending acceptance. No real family network sharing, actual reminders, provider interpretation or photo adapter is claimed as implemented by this task.

## Evidence and limitations

The corpus setup/assertion adapter initializes an independent in-memory SQLite database for every sentence, reads its JSON state, calls the actual shared JS engine, commits its result and compares re-read state with independent handwritten oracles. This is real SQLite execution of the portable core, **not** execution of the iOS SwiftData writer, Apple Speech or JavaScriptCore. The SQL table contains a state JSON payload, not a replica of SwiftData internals. Five host-app XCTest methods cover the iOS transaction adapter in source but were not run here.

The schema adds one entity and one optional item column. SwiftData inferred additive migration, App Group persistence, operation conflicts/reopen and legacy disk fixtures require Xcode/Mac verification before release. The feature flag disables the entry point; it does not undo this schema addition. Do not test migration on the only user store. Back up the whole container per [migration plan](../refactor/DATA_MIGRATION_PLAN.md). Workspace history grows with operations; no retention/compaction policy is implemented. JSON payloads do not provide family sync or enterprise inventory management.

## Reproduction

Use Node 24+ (node:sqlite) and the supplied original ZIP. The corpus is not bundled into the app or committed as implementation input. Extract README/development/regression/heldout into a local directory, then set VOICE_CORPUS_DIR to it. The scripts default to /tmp/lifebar-voice-corpus in this workspace.

```sh
node --check Shared/Voice/HouseholdVoice.js
node --test --test-isolation=none tests/voice/engine.test.cjs
node scripts/voice/evaluate.cjs development
node scripts/voice/evaluate.cjs regression
node scripts/voice/accept-heldout.cjs
python3 scripts/static_audit.py
python3 scripts/check_phase15_contracts.py
python3 scripts/check_mvp_contracts.py
PYTHONPATH=/tmp/lifebar-voice-python python3 scripts/check_swift_syntax.py
git diff --check
```

A corpus run exits 1 when strict state acceptance (<98% or any severe flag) fails; metrics still write to docs/voice/results. Do not interpret a successfully generated report as a passing acceptance run. The initial isolated node --test attempt failed in this environment; disabling test-process isolation allowed all 20 core tests to run. Grammar parsing uses tree-sitter 0.27.0/tree-sitter-swift 0.7.4 installed task-locally in /tmp; it is not compilation.

## Corpus discipline and oracle assumptions

Development: 330 sentences/66 scenarios; regression: 110/22; heldout: 110/22. No scene crosses splits. They are synthetic paraphrases, not independent real speakers. Fixtures use fixed 2026-12-10 noon UTC; fixture reminder targets explicitly use America/Los_Angeles. Fixture authoring uses known initial records, explicit list IDs/permissions, and known purchase quantities; unknown quantities/brands stay null. Vague query setups were instantiated as concrete records in fixture files. Query-02 supplies 1 gallon whole milk as a reproducible assumption; stale records use 2026-10-26. A yogurt without a stated quantity remains unknown except where the setup says one cup. Five location overrides, one explicit bottle unit, and the explicit bag-of-flour amount are handwritten utterance-level oracle variations, not interpreter rules.

The oracles are deterministic and never ask the interpreter/model to grade itself. They deliberately use strict identity and do not accept arbitrary fuzzy product equivalence. Dozen and count amounts are normalized in scoring; other unit/descriptor equivalents may be conservatively rejected. Therefore exact-string identity failure is not necessarily an unsafe database write; see all actual/expected states and the separate severe flags.

After development/regression, the engine SHA-256 was frozen in ACCEPTANCE_FREEZE.json. Only heldout setup/expected-behavior specifications were printed for oracle construction, not heldout utterances. The separate accept-heldout script verifies the hash before loading heldout. No interpreter/reducer changes followed acceptance. The fixture author was the same agent, so this is a mechanically separated frozen evaluation, not an independent human review. Future tuning against these failure results invalidates their use as a new blind set; obtain a fresh heldout set then.

## Next engineering work

Independent review is required. The measured heldout failures show that additional regex breadth is not enough for the intended product: design/version an AI intent adapter with grounded product references and conservative ambiguity handling, strengthen scope/pronoun and plan-vs-purchase reasoning, use portable contract fixtures across adapters, then validate on fresh blind data. Do not send entire corpora in a system prompt. Keep deterministic amount/specification/permission/replay checks and atomic Undo. Real American English speakers, accents, pauses, kitchen noise and device tests are still needed; current timings and accuracy do not measure ASR.
