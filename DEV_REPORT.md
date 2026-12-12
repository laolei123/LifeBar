# Latest development report — MVP first: API comparison preparation

Date: 2026-12-12. Starting commit f0ddec1a7d6d0d81a253d28601556f5821766397, branch feat/household-shopping-assistant; initial working tree clean and two local commits ahead of origin. No remote synchronization or publication performed.

**Completed bounded work: paired real-API benchmark preparation, shared USD 10 spending guard and updated MVP scope/sequence. Paid comparison and model selection remain BLOCKED. No application feature completion or release acceptance is claimed.**

## Changes

- Added one paired runner for Gemini/OpenAI with 300 new instructions per model, identical minimized context/fixtures, alternating order, no automatic fallback/retry, all failure/correction outcomes, tokens, reconcilable estimated costs and text-to-local-execution latency. It imports the existing real providers, schema/context, deterministic reducer and oracle; fixture/reference answers never enter a request.
- Added a durable local SQLite budget ledger shared across models/processes/restarts. Ceiling is at most USD 10 total, reserved atomically before HTTP and rounded upward; successful/failed/unknown calls never refund reservations. Duplicate event/cap/pricing changes fail closed. This is conservative local rate-based protection, not a provider billing guarantee or permission to create another ledger/budget.
- Added 300 unique US-English utterances across 30 handwritten scenario families, isolated initial states and explicit assertions. This is agent-authored development comparison data, not a blind or independently reviewed acceptance set. Reference execution tests validate the oracle only and are not scored as AI predictions. Identity comparison normalizes case/whitespace; representational annotation risks are documented.
- Updated approved scope for the owner's purchase-history/strict same-specification price lookup and actual recorded spending, imports/long receipts, editable exports/web links, trial/Pro and offline requirements. Added a small bounded task sequence using existing modules, without new architecture. Expiration-by-batch and automatically updating expiration/replacement LifeBars remain mandatory.
- Preserved all Swift/application/Worker business source, schema, speech, lifecycle, transactions, Undo, existing prompt and offline interpreter. Current PURCHASE couples records to stock; this conflicts with target list-only/history-only operation and is explicitly assigned to a later bounded task, not silently reclassified as complete.

## Actual verification

38 new Node unit/fixture tests, 108 existing Worker tests and 20 existing reducer tests passed. Worker TypeScript check, two new JS syntax checks, three source/configuration contract scripts and Swift grammar parsing of 50 files passed. The initial child-stdout test failure was corrected; final results and precise check types are in [VERIFICATION.md](docs/voice/mvp/VERIFICATION.md).

Actual paired API preflight exits 2 BLOCKED: GEMINI_API_KEY, OPENAI_API_KEY, VOICE_GEMINI_MODEL, VOICE_OPENAI_MODEL and current verified pricing are missing. Managed cloud configuration also has no secrets. **Zero provider attempts, no live accuracy/cost/tokens/latency result, no winner.** The owner has approved USD 10 total; budget approval is no longer a blocker. No mock result counts as semantic evidence.

No Xcode/XcodeGen/Swift/xcrun/Simulator. No native compilation, Swift XCTest, disk migration, device voice, StoreKit, service authentication or full product E2E executed. Feature flag remains false. Reports: [API status](docs/voice/mvp/API_STATUS.json), [execution protocol](docs/voice/mvp/README.md), [bounded delivery plan](docs/voice/mvp/MVP_DELIVERY_PLAN.md). Historical V2 reports remain dated evidence.

## Stop/dependency

Configure provider keys through secure server secrets, never chat/source/client/logs. Discover accessible compatible candidate IDs and verify their official current rates, then run the one paired command with the same preserved ledger and approved total ceiling. Do not run older individual/fallback benchmarks against additional budgets. Do not choose a primary or enable the new entry from offline tests. Mac/device and independent acceptance remain separate release gates. No push, deployment, merge or dependent product implementation was performed. REVIEW_REPORT.md remains untouched for independent acceptance.
