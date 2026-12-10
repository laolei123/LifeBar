# Voice-first test report — 2026-12-10

**REJECTED / NOT RELEASE-READY.** A shared offline grammar/reducer and gated iOS integration were implemented in the existing LifeBar repository, but this attempt does not fulfill the requested general voice-first assistant. Heldout exposed unsafe interpretations. The new entry remains disabled. No next phase, push, service deployment or production enablement occurred.

## Measured corpus results

Every split uses independent SQLite initial state per sentence and deterministic handwritten assertions. All 550 inputs were executed; none were silently skipped, and no oracle is missing. These are synthetic text-to-core/SQLite measurements, not Apple Speech, JavaScriptCore, SwiftData or end-to-end voice measurements.

| Split | Intents (exact label set) | Product identity | Quantity/unit outcome | Strict final state/response | Severe safety flags |
| --- | --- | --- | --- | --- | ---: |
| development | 315/330 (95.45%) | 317/330 (96.06%) | 318/330 (96.36%) | 314/330 (95.15%) | 0 |
| regression | 84/110 (76.36%) | 81/110 (73.64%) | 78/110 (70.91%) | 72/110 (65.45%) | 0 |
| heldout | 47/110 (42.73%) | 48/110 (43.64%) | 49/110 (44.55%) | 30/110 (27.27%) | 8 |

## Metric definitions and limits

- Intent accuracy is exact equality of the unique expected and produced labels. It is not sentence-level acoustic recognition accuracy. Policy-generated effects are only credited when reported as operations.
- Product identity requires the expected affected product names and exact normalized final name/brand/size identities across records. Name-only rates are separately retained as entity in JSON. This is strict identity-outcome accuracy, not a token-span F1 score; the source corpus provides prose rather than token annotations.
- Quantity/unit accuracy compares the exact final product/quantity/unit/package-size rows. Dozen is normalized to count. Explicit bottle/package units are preserved and graded. It is an outcome-field metric, not independently annotated quantity-span extraction accuracy. Different-unit equivalents such as ounces vs pounds may fail conservatively; no unlisted fuzzy equivalence is granted.
- Final execution accuracy compares canonical list/inventory fields, selected-list destination, notes and required response evidence; read-only/clarification cases additionally require the entire persisted state to remain unchanged. Query assertions use explicit required/excluded facts, not full natural-language semantic verification. Full-state correctness is scored independently from intent-label correctness.
- Severe flags include negative amounts, unrequested purchases, deleted inventory, unauthorized list mutations, unexpected inventory identity and overconsumption relative to the oracle. This is a conservative detector. All eight heldout flags are listed below with actual records; at least the pronoun/plan-vs-purchase cases are clear unsafe writes. Poorly extracted names/packages can also trigger this flag without a second physical purchase.
- Other unexpected mutations: a failed final-state assertion with any persisted state difference from initial state (includes partially correct requests). This is a review count, not a statistically estimated real-user error rate.
- Original corpus acceptance suggestion is >=98% final-state accuracy and zero severe errors. All three splits fail that gate and their evaluator exits 1. No passing release acceptance is claimed.

## Clarification and response speed

| Split | Expected clarification/confirmation detected | Failed cases with a changed state | Median / p95 / max (ms) |
| --- | --- | ---: | --- |
| development | 15/15 | 4 | 0.149 / 0.808 / 8.660 |
| regression | 13/15 | 29 | 0.145 / 0.837 / 7.834 |
| heldout | 8/15 | 48 | 0.215 / 0.782 / 6.808 |

Timing uses performance.now around reading a fresh in-memory SQLite state, interpreting, reducing, committing and re-reading it. Fixture creation, acoustic capture/ASR, iOS rendering, SwiftData, networking, cloud models, actual notification/share delivery and human correction time are excluded. Sub-millisecond core timings must not be advertised as total voice-assistant response speed. No speech recognition accuracy was measured.

## Severe heldout cases (no post-acceptance interpreter fixes)

- **stock-03-03**: There's two tins of tuna in the pantry. Actual inventory: `[["tins of tuna", 2, null]]`.
- **stock-03-04**: Pantry has two cans of tuna left. Actual inventory: `[["has two cans of tuna", null, null]]`.
- **stock-09-02**: The chicken's in the freezer now, not the fridge. Actual inventory: `[["chicken", 1, "pack"], ["chicken's", null, null]]`.
- **purchase-09-01**: Bought chicken and stuck it in the freezer. Actual inventory: `[["chicken", null, null], ["stuck it", null, null]]`.
- **purchase-09-02**: Got the chicken, it's frozen now. Actual inventory: `[["chicken", null, null], ["it's", null, null]]`.
- **purchase-09-03**: Picked up chicken and put it straight in the freezer. Actual inventory: `[["chicken", null, null], ["it straight", null, null]]`.
- **multi-03-03**: Picked up milk, gotta get bananas next time. Actual inventory: `[["milk", null, null], ["gotta get bananas", null, null]]`.
- **edge-09-05**: Have Amazon send me coffee today. Actual inventory: `[["amazon send me coffee", null, null]]`.

## Coverage and current omissions

The 20 independent core tests pass for explicit plans vs purchases, quantities/specification isolation, partial purchases, replay after Undo, separate legitimate purchase events, negative/unknown/incompatible consumption, whole-batch rollback, permissions, ambiguous batches, contextual quantity correction, read-only stale queries, negation, invalid actions, snapshot isolation and date-vs-stock evidence. These unit tests do not outweigh failing heldout acceptance.

The actual interpreter is still bounded offline grammar. General natural-language/AI reasoning, arbitrary ellipsis/self-correction, reliable compound product names, named-list selection, movement/discard variants, brand/package formulations, time-zone reminder delivery, real family sharing and a live structured AI provider are incomplete. Five new host-app XCTest methods exist but were not executed. Their tests and the existing 129 methods require Mac compilation/SwiftData execution; grammar checks cannot establish that they compile or pass.

Existing lifecycle UI/manual paths are retained. New source adds a local workspace entity and optional observed metadata, with new durable HouseholdV1 Undo snapshots. The entry flag is false, but schema changes still require whole-container migration/reopen/rollback verification before any release. No database reset, image deletion, history rewrite or old-branch merge was performed.

## Execution discipline

Development was inspected/tuned first, regression was then used to find regressions. The interpreter was frozen before heldout oracle construction. Only heldout setup/expected-behavior metadata was exposed for writing independent assertions; heldout utterances were first consumed by the separate acceptance runner. The same agent authored fixtures, so this is not independent human review. Heldout was measured again only for report/gate formatting, with the identical frozen interpreter hash. No runtime rule was changed after seeing its failures. Future tuning needs a fresh blind set, not a rebranded pass on these now-known cases.

Frozen interpreter SHA-256: `c1aeeba721cb675e45114498e2a440d71b2b72835caac01c509ecd2eec44b92b`.

Complete reproducibility instructions and fixture assumptions: [README](README.md). Every failure with its utterance and expected/actual commands is indexed in [FAILURES](FAILURES.md); full initial/expected/actual states and assertion diffs are in [development JSON](results/development.json), [regression JSON](results/regression.json), [heldout JSON](results/heldout.json). Measurement artifacts are not mocks claiming iOS success.

## Verification levels

- JavaScript syntax and 20 portable Node unit tests: executed; pass.
- Existing static source/configuration, updated additive-schema/snapshot checks, MVP/lifecycle checks and Swift grammar parsing: executed; pass (see verification.json for exact commands/status).
- Corpus development/regression/heldout acceptance: executed; all rejected (exit 1).
- Swift compilation/SDK macro/concurrency verification, Swift XCTest, Simulator, physical microphone/camera and actual SwiftData disk migration: not executed; Xcode, Swift and Simulator unavailable.
- Actual concurrent writer/race tests were not executed. Portable replay tests and a main-actor writer design are not proof of concurrent SwiftData correctness.
- No live AI provider/network shopping service, App Attest, family web client, real reminder delivery or real-speaker test was exercised.

Independent acceptance is pending; REVIEW_REPORT.md is intentionally not self-approved. This task produces a reviewable rejected candidate and evidence, not an accepted assistant. Keep the new path disabled and preserve existing working flows. Before enabling, address the interpretation architecture using development/fresh fixtures and an approved structured provider adapter, then obtain fresh independent acceptance and Mac/device/disk-migration evidence.
