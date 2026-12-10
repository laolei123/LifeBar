# Voice First V2 — actual API, model comparison and cost report

**BLOCKED / NOT ACCEPTED.** Source integration exists, but real Gemini/OpenAI semantic calls made by this task: **0**. Required server secrets are absent. Model IDs, approved spending limit and verified current pricing are not configured. No real AI accuracy, best primary model, live fallback quality, measured model cost or end-to-end voice result can be reported.

## Results by execution mode

| Mode | Actual status | Semantic API calls | Accuracy/cost/latency |
| --- | --- | ---: | --- |
| Gemini single model | Preflight BLOCKED | 0 | Not measured |
| OpenAI single model | Preflight BLOCKED | 0 | Not measured |
| Gemini -> OpenAI | Preflight BLOCKED | 0 | Not measured |
| OpenAI -> Gemini | Preflight BLOCKED | 0 | Not measured |
| Multi-turn actual model | Preflight BLOCKED | 0 | Not measured |
| Independent new acceptance | No reviewed new set/final model freeze; not run | 0 | Not measured |
| Real audio -> ASR -> model -> native state | No iOS device/Xcode or recordings; not run | 0 | Not measured |

The old 550 inputs were rerun only as a **local-parser baseline**, now all marked known data (including original heldout). No new grammar/sentence rules were added. Local field/oracle metrics are not extraction F1 or independent evidence and are not directly comparable to all V1 submetrics; see the annotation audit.

Local baseline: intent 446/550; product identity outcome 453/550; quantity/unit outcome 445/550; final state 416/550 (75.64%); conservative serious safety flags 8. It remains unsuitable as the complex-language primary engine. Unfinished 134/550; clarification/confirmation requests 73/550, of which 36 correspond to expected CLARIFY/CONFIRM and 37 do not. Local planning unavailability: 0; deterministic V2-plan safety rejections are not a meaningful local-parser rate.

Local-only median/p95/max were 0.233/0.923/16.582 ms for the recorded run. For local mode these exclude microphone/ASR, network, real model, iOS render/persistence and human correction; the runner measures context construction through core/SQLite result, excluding grading. Real model text timing would also include provider HTTP but still exclude Apple auth and device rendering; they are not voice-assistant response time.

## What was actually verified

- Worker TypeScript check and 108 offline tests passed: 76 preserved Worker tests plus 32 V2 contract/business/transport/receipt tests. Mocked provider responses are explicitly labeled and excluded from all semantic accuracy/cost comparisons.
- Existing 20 portable execution tests passed, preserving transaction/replay/Undo safeguards.
- Swift grammar parsing accepted 50 files; existing configuration, additive schema/snapshot and MVP checks passed. No Swift compilation, Swift XCTest, Simulator, real SwiftData migration or device verification occurred.
- Wrangler 4.171.0 bundled successfully using deploy --dry-run with task-local config/logs. Initial run failed because its global config directory was unavailable; the task-local retry succeeded. No Worker/KV/DO migration or service was deployed.
- Mock transport tests cover strict request schemas, invalid output/IDs, deadlines/fallback, clarification without forced retries, concurrent duplicates, changed-body conflicts, durable pending receipts and fail-closed authentication. This is not real Google/Apple/OpenAI/Cloudflare interoperability evidence.
- A source comparison verifies offline interpret() byte-for-byte unchanged from commit 603c899. Changes are provider/contract/executor/context/client integration rather than more grammar rules.

## Model selection and costs

The comparison tool reports selectedPrimary=null and productionAccepted=false. V2 does not inherit the historical legacy Worker defaults as a measured winner. Model discovery is also blocked without credentials. Once available, discover permitted IDs, verify Structured Output compatibility, then run complete real single/dual comparisons with the same prompt/source/fixture cohort. Rank only complete live evidence meeting accuracy/safety gates, then quality, cost and p95; fresh independent acceptance is still required.

No paid provider call was issued by this task. Cost incurred by this runner for such calls is zero; measured price-per-correct-operation and real token/cost distributions are **unavailable**, not zero-cost models. The live runner records actual returned input/cached/output/reasoning tokens, both fallback attempts and reported model version when available. It uses operator-verified rate sources/dates for an estimated USD ledger, not a provider invoice. Failed/incomplete calls without usage remain unknown; cost-completeness cannot be claimed. Cached/thinking-field absence assumptions are documented in code; inspect actual API billing behavior before financial comparisons. Conservative pre-call reservations are not an official billing hard cap.

## iOS and product status

The disabled V2 path now targets the real authenticated Worker, not the grammar parser. Keys remain server-side. Native shopping rows/LifeBars display actual data; only brief operational/clarification feedback is shown, not a chatbot history. Input stays editable; explicit retries retain the local application event identity, while a new planning attempt may incur another charge after failure. A successful application receipt prevents repeating inventory changes even after Undo. Same-attempt server retries coalesce/cache only when their body hash matches.

The UIKit/SwiftUI/JavaScriptCore/App Attest adapter has not been SDK-compiled or runtime verified. The external trusted Apple verification/enrollment service, signing capabilities, secure application proxy configuration, Cloudflare namespace bindings and actual provider access remain prerequisites. New data models/Undo from V1 are preserved; no destructive store migration or branch merge occurred. Mandatory expiry/replacement LifeBars remain in place. Feature flag stays false.

## Failure data and remaining blockers

There are **no real-model semantic failure cases yet**, because zero semantic API calls occurred. Empty real-model failure logs are not passing results. All known annotation/failure-layer issues are indexed in ANNOTATION_INDEX.json and ANNOTATION_AUDIT.md. Local diagnostic results are available under runs/local-results.json but intentionally gitignored because diagnostic contexts can contain private information. Existing V1 failure artifacts remain historical and are not relabeled as V2 blind evidence.

Blocked prerequisites: secure server GEMINI_API_KEY / OPENAI_API_KEY; actual compatible candidate IDs (discover after credentials); approved budget and pricing sources; reviewer-adjudicated gold expectations; new separately authored/reviewed acceptance data after model/prompt/logic freeze; deployed/authenticated staging verifier/Worker for service tests; Mac/iPhone/real speakers for acoustic and persistence validation. No model selection, acceptance freeze, independent set completion, deployment or next task is self-approved.
