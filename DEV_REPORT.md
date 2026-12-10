# Latest development report — Voice First V2

Date: 2026-12-10. Starting commit 603c899d1257e407fd53c31ab304a1574a7c4c4d, feat/household-shopping-assistant; initial working tree clean.

**Outcome: source integration and test preparation completed; real semantic evaluation, model selection and release acceptance BLOCKED. Feature flag remains false.** No real Gemini/OpenAI semantic API call occurred. Missing secure server keys, compatible candidate configuration, approved budget/current prices and staging/device prerequisites prevent the requested real comparison. No simulated output is counted as AI accuracy.

## Changes

Preserved existing project/interfaces/models, deterministic execution, transactions, history/Undo, image/date evidence and usable legacy/manual paths. Offline interpret() is byte-identical to the starting commit: no added keywords, regex or test-sentence rules. Shared VoicePlanV2 contract now bridges real server-only Gemini responseJsonSchema and OpenAI strict json_schema providers to the existing reducer. Provider choice/model IDs are external configuration, with bounded fallback and actual usage telemetry.

Selectively reused Worker HTTP/auth/quota/verifier code and iOS concrete App Attest/Keychain adapters from audited phase4 7aae224; no branch merge or old iOS model/planner replacement. Added authenticated /v2/voice/plan, durable per-attempt planning receipts and concurrent retry/hash-conflict handling. Source signing configuration and a real URLSession client were connected to the gated UI. Canonical state is reread/revalidated after network await; model output never receives a ModelContext. Native shopping rows/unchanged LifeBars present actual results rather than a chatbot history.

Fixed execution-boundary gaps: explicit existing-ID movement, replacement, structured read-only facts, multi-remove authorization, duplicate purchase proposals, stale record checks and estimated remainders from old stock. Such rules are deterministic business validation, not expanded language parsing.

## Actual evidence

- Worker TypeScript checking and 108 offline tests pass (76 preserved + 32 V2). Mock transports are labeled and excluded from semantic metrics/cost.
- Existing 20 portable reducer tests pass. Swift grammar and existing source/config/schema/snapshot/MVP checks pass; grammar is not Swift compilation.
- Wrangler local dry-run bundles; initial default log/config path failed, retry with /tmp paths succeeded. No actual deployment, DO migration or namespace creation occurred.
- All original 550 cases are known development/regression now. Local-parser baseline: 416/550 strict final outcomes, 8 conservative severe flags, 134 unfinished; not a new independent benchmark or AI result.
- Gemini/OpenAI singles, both fallback orders, actual-model multi-turn and model discovery preflight BLOCKED with zero semantic calls. API cost per operation, live p95, semantic accuracy and best model are unmeasured.
- Annotation specifications indexed for all 110 scenarios; disputed policies/units/variants/response assertions recorded without changing gold or product behavior merely to pass. New independent-set requirements and frozen execution/seal tools exist, but no new reviewed independent set or final-model freeze is claimed.
- No Xcode, XcodeGen, Swift compiler or Simulator. No Swift XCTest, disk migration, Apple authentication, real Cloudflare runtime or physical voice/audio test ran.

## Deliverables and stop

[Actual API/model/cost report](docs/voice/v2/LIVE_API_REPORT.md), [model comparison](docs/voice/v2/MODEL_COMPARISON.md), [cost status](docs/voice/v2/COST_REPORT.json), [annotation/failure-layer audit](docs/voice/v2/ANNOTATION_AUDIT.md), [new acceptance requirements](docs/voice/v2/INDEPENDENT_ACCEPTANCE_SPEC.md), [integration/reproduction](docs/voice/v2/README.md), [changes/provenance](docs/voice/v2/CHANGELOG.md). Exact command results: docs/voice/v2/verification.json.

Required next inputs: GEMINI_API_KEY and OPENAI_API_KEY through secure server secrets (never chat/iOS/Git), approved real-call spending bound and verified rates; discover/verify candidate model IDs afterward. Staging verifier/Worker and Mac/iPhone/new independent reviewer data remain additional gates. Generic context retrieval, actual bulk-confirm/share/reminder support and real API integration require measured review. New entry stays disabled. No push/deployment/next task is authorized. REVIEW_REPORT remains reserved for independent acceptance.
