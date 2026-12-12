# Development report — independent purchases and native corrections

Date: 2026-12-12. Starting verified GitHub/local HEAD: 910ba407d6ee6247bf109a2be8eef6e42c6ca718; branch feat/household-shopping-assistant; initially clean. Owner accepted synchronization/source review, not product release. Standing development-branch synchronization rules are now in AGENTS.md.

## Actual changes

- PURCHASE now appends independent records in the existing workspace JSON, never TrackedItem inventory or a LifeBar. No new database entity/schema. Stock observations and optional lifecycle tracking remain separate. Unknown purchase date stays null; recordedAt does not masquerade as a purchase date.
- Existing stock, dates/evidence, images, IDs, history and old operation formats remain untouched. Older workspace JSON without purchases remains readable; old stock is not reclassified/deleted or turned into invented history.
- Both V2 structured plans and the legacy Quick update route use the history-only purchase behavior. Legacy mixed purchase/lifecycle changes share one context/save and the existing HouseholdV1 Undo record; lifecycle event reversal is retained. No new recognition keywords/regex/sentence rules. The JS interpret() body is byte-identical to the baseline; Swift recognizer only changes existing purchase branches' typed action.
- Native shopping/purchase sections are accessible independently of the gated AI entry. Add/edit/delete lists and purchase rows, mark Bought, clear optional quantities/brand/specification, and Undo through the same deterministic writer. Stale open editors cannot overwrite a newer workspace revision. Inventory/LifeBars retain their existing editor/completion paths and now offer undoable removal. Inventory metadata/specification editing still needs a later focused UI task; not all AI-result fields across every domain are declared finished.
- Relevant purchase IDs are included in bounded context for correction/read-only queries; they cannot be consumed as stock. Same-event replay, duplicate same-product purchases in one plan, readonly permissions and mixed-operation rollback remain guarded. No model can access the database.
- Updated 20 purchase-containing assertions in the prepared 300 cases to the explicitly approved history-only rule and added independent purchase-state assertions. Original 550 artifacts/scores remain dated historical data. No real-model result is claimed from this change.
- Added secure key loading and existing Mac/Xcode build steps to README; no new test framework, architecture/planning report or external service was introduced.

## Tests actually executed

- `npm --prefix worker run typecheck`: pass.
- `npm --prefix worker test`: 111 pass (108 preserved/adapted + 3 new purchase/context cases); mocked transport is not AI accuracy.
- `node tests/voice/engine.test.cjs`: 30 pass, including 10 new separation/edit/delete/Undo/replay/legacy-payload/permission/rollback tests.
- `node tests/voice/mvp-benchmark.test.mjs`: 38 pass (local budget/oracle checks, not 300 real API results).
- `python scripts/static_audit.py`, `python scripts/check_phase15_contracts.py`, `python scripts/check_mvp_contracts.py`: static checks pass. Swift grammar parser accepts 51 files; 138 XCTest methods inventoried but NOT executed.
- JS syntax checks and diff whitespace checks pass. Initial runs exposed obsolete purchase-to-stock test expectations and a grammar/static-check failure; these were corrected under the approved product rule without weakening the checks.

## Unverified / blocked

Gemini/OpenAI real semantic calls: **0**. Actual model discovery and paired-run preflight both exit 2 BLOCKED: secure keys and explicit candidates/current verified prices absent. USD 10 total is approved; no further budget is requested. README explains safe server Secrets or local non-echoed interactive environment loading. Never send keys in chat/source/client/logs.

Owner confirmed no Mac is currently available. This Linux runtime also has no Swift/Xcode/XcodeGen/xcrun/Simulator. Native UI, new legacy transaction bridge, Swift XCTest, real disk migration/reopen, device speech and subscriptions remain UNEXECUTED. Grammar/portable tests do not establish native compilation or runtime safety. New LLM entry remains false; no release acceptance.

## Remaining / next

Secure keys/model-rate setup -> actual paired 300-case test using one preserved ledger; obtain a Mac for compile/XCTest/disk migration/native smoke checks in parallel. Then fix measured failures and continue the approved small MVP tasks: inventory metadata correction, camera/OCR/long receipts, cross-input dedup, price/history/spending, exports/editable web lists, grounded suggestions and StoreKit. No current full MVP/shippable/chargeable completion claim.

This scoped stage is committed/pushed under the owner's standing authorization after local sensitive-content review. The final reply records actual final GitHub/local SHA equality; this report is a pre-push development snapshot. No main merge, force push, branch deletion or deployment. REVIEW_REPORT.md is unchanged for independent acceptance.
