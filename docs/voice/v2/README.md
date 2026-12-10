# Voice First V2 — LLM semantic boundary

Status: source integration implemented; live AI evaluation and release acceptance BLOCKED. Config.householdVoiceEnabled remains false. No API credential is present in this environment. No model winner, real AI accuracy, API cost or real-device success is claimed.

## Architecture

Native final speech transcript / typed auxiliary input -> bounded relevant local context -> authenticated `/v2/voice/plan` Worker -> provider-neutral Structured Output -> strict envelope/reference/evidence validation -> local current-state/version/permission checks -> existing deterministic reducer -> existing ItemOperations transaction + durable history/Undo -> native shopping rows and LifeBars.

Gemini uses `generationConfig.responseMimeType=application/json` with `responseJsonSchema`. OpenAI uses Chat Completions `response_format=json_schema` with `strict=true`. The shared contract is Shared/Voice/VoicePlanV2.js; provider adapters implement LLMProvider. Provider credentials are only read from Worker/server environment secrets. The iOS client knows neither provider key. V2 model IDs and primary order have no guessed defaults: set VOICE_GEMINI_MODEL, VOICE_OPENAI_MODEL and VOICE_PRIMARY_PROVIDER only after actual model evaluation. Legacy V1 Worker model defaults are not a V2 selection result.

The existing offline interpret() implementation is unchanged byte-for-byte. No new keyword, regex or fixed-sentence semantic rules were added. Offline parsing remains accessible through the legacy/basic path; the V2 UI uses the server by default and never silently substitutes the offline parser for a complex instruction after a network failure. Deterministic rules were extended for replacement, existing-ID storage moves, read-only structured query/suggestion facts, stale-estimate handling and authorization/replay guards. This is application validation, not language understanding.

The Worker sources were selectively recovered from the already-audited phase4 head 7aae224a6a1579d9578d94621aebda8703a8c126. No branch was merged and no old quantity-centric iOS model/planner was imported. Existing request authentication, App Attest verifier boundary, body limits and quotas are reused. V2 adds a verified-device/event Durable Object for request coalescing, hash-conflict detection, durable completed-result receipts and pending/failed receipt handling. Cached plans expire after 24 hours. This is a planning receipt, not an inventory transaction. After a crash/failed attempt an explicit retry uses a new planning attempt ID; the local application event ID is retained, and successful application receipts prevent duplicate inventory even after Undo.

## Context and data minimization

Context contains the utterance, selected/referenced/named lists, relevant inventory, quantities/specifications, observation timestamp/verification, focus references, recorded aliases/preferences, up to four compact recent operation summaries, local date/timezone and locale. Limits: 20 inventory records, 12 list headers, 40 rows per relevant list, 20 aliases and 10 relevant preferences. No raw images, full before snapshots, credentials or entire history is sent. Lexical matching is used for retrieval ranking only, never to infer an action. Incomplete coverage is explicit; a missing record is not proof of absence.

A limitation remains: the current planner has no second-pass retrieval tool. A global query without product/location/focus relevance may need additional data rather than a user clarification. Measure that unfinished/confirmation rate in real evaluation; do not hide it by returning an invented answer or claiming perfect context support.

All operation IDs must come from provided context. New entities receive local IDs from the executor. A literal utterance quote and typed basis are required, but these do not mathematically prove the model interpreted it correctly. Real semantic testing remains essential. Multiple removals require explicit external confirmation; the model cannot self-authorize a batch clear. Actual bulk-clear confirmation UI is not implemented. Duplicate purchase intents and variant-mismatched targets reject rather than silently merging. Native storage still owns the final atomic commit and conflict-aware Undo.

## iOS status

VoiceLLMClient sends signed exact JSON bytes to an HTTPS application origin, rejects redirects, bounds responses and keeps failures editable. It reuses the concrete AppAttestAuthorizer/SecureStore source from the audited branch. Provider API keys are never stored on the device. Configure public `voice.workerOrigin` / `voice.verifierOrigin` via App Group settings and the preliminary application secret through Keychain `voiceAppSecret`; these are operator configuration, not built-in credentials. Device identity is generated locally and stored in Keychain. App Attest capability settings were restored; real Apple provisioning and the external verifier remain unconfigured/unverified.

ItemOperations takes a canonical snapshot before awaiting the server, then rereads and compares it immediately before applying the returned plan. Manual edits or permission changes cannot be overwritten by a stale plan. Replay checks precede paid requests and commits. UI response text is short operational feedback, with native shopping rows and existing LifeBars; no chat-history UI was introduced. Entry remains disabled. Swift grammar checks are not compilation, SwiftData migration, actor-isolation or App Attest device verification.

## Setup and actual-call commands

Use a secure **server** environment with GEMINI_API_KEY and OPENAI_API_KEY. Never paste their values into chat, source, test fixtures, iOS settings or commits. Cloudflare production secrets must be bound through the operator's secret management. Staging still needs actual QUOTA_KV, trusted verifier/enrollment endpoints, App Attest provisioning and the new VOICE_PLANS binding/migration; none were deployed in this task.

After keys are available, run worker/scripts/list-provider-models.mjs on the server to discover permitted IDs, then verify Structured Output compatibility and official pricing before selecting candidates. A discovery list is not a measured winner. Set verified candidate model IDs and an approved test budget. Supply a server-local pricing JSON keyed by provider:model; each value requires numeric inputPerMillion, cachedInputPerMillion, outputPerMillion plus source URL and asOf date. No invented price table is bundled. Usage estimates use returned tokens (including Gemini thoughts where reported); failures without usage remain unknown, never free. A pre-call conservative reservation bounds this runner's planned spend, but it is not an official billing hard cap or invoice. Use provider-side billing controls where available and independently verify rates.

```sh
npm --prefix worker ci
npm --prefix worker run typecheck
npm --prefix worker test
node --test --test-isolation=none tests/voice/engine.test.cjs
node --experimental-transform-types worker/scripts/live-benchmark.mjs --mode=gemini --pricing="$VOICE_PRICING_FILE" --max-usd="$VOICE_BENCH_BUDGET_USD"
node --experimental-transform-types worker/scripts/live-benchmark.mjs --mode=openai --pricing="$VOICE_PRICING_FILE" --max-usd="$VOICE_BENCH_BUDGET_USD"
node --experimental-transform-types worker/scripts/live-benchmark.mjs --mode=fallback-gemini-first --pricing="$VOICE_PRICING_FILE" --max-usd="$VOICE_BENCH_BUDGET_USD"
node --experimental-transform-types worker/scripts/live-benchmark.mjs --mode=fallback-openai-first --pricing="$VOICE_PRICING_FILE" --max-usd="$VOICE_BENCH_BUDGET_USD"
node --experimental-transform-types worker/scripts/live-benchmark.mjs --mode=gemini --dialogues=tests/voice/v2-dialogues.json --pricing="$VOICE_PRICING_FILE" --max-usd="$VOICE_BENCH_BUDGET_USD"
node --experimental-transform-types worker/scripts/live-benchmark.mjs --mode=local
node worker/scripts/compare-models.mjs
```

The four actual-call modes exit 2 before any request when credentials/model IDs/budget/pricing are absent. No test transport injection exists in this runner. Raw result/usage diagnostics are gitignored because future test contexts may contain private data; publish reviewed aggregate and redacted failures only. The provided dialogue is known synthetic development data, not independent acceptance. Real acoustic testing still requires a physical iPhone and separately consented speakers.

## Reports and acceptance

[API/model/cost report](LIVE_API_REPORT.md), [annotation/failure-layer audit](ANNOTATION_AUDIT.md), [all 110 known scenario specifications](ANNOTATION_INDEX.json), [fresh acceptance requirements](INDEPENDENT_ACCEPTANCE_SPEC.md), and verification.json distinguish actual checks from blocked measurements. The exposed original heldout is never blind V2 evidence. Obtain a new independently authored/reviewed set and freeze model IDs, prompt, contracts, execution logic and grading before final acceptance. Do not turn a safe refusal or a transport mock into semantic accuracy.
