> Voice First V2 integration: see [current V2 instructions](../docs/voice/v2/README.md) and [actual evidence/blockers](../docs/voice/v2/LIVE_API_REPORT.md). The legacy defaults and historical verification below are not a V2 model-selection or live-accuracy result. No service was deployed by the V2 task.

# LifeBar Worker — Phase 3A

No-login AI parsing proxy for `com.leisir.lifebar`. Parsing returns **proposals only**; it never writes the iOS database. TypeScript, Zod, Cloudflare Workers, a Durable Object coordinator and KV. This branch is based on `main`; it does not depend on the unmerged Phase 2 UI branch.

## Layout

```text
worker/
  src/index.ts          Routing, authentication, bounded input, response/error contracts
  src/input.ts          JSON/multipart image parsing and MIME/base64 checks
  src/schemas.ts        Strict Zod inputs/outputs, date grounding, confirmation policy
  src/prompts.ts        Shared integrity rules and endpoint-specific model instructions
  src/providers.ts      AIProvider, Gemini/OpenAI adapters, JSON validation and failover
  src/verification.ts   Mockable AppleVerifier and fail-closed HTTPS verification hook
  src/quota.ts          Serialized monthly quotas/bursts, coalesced KV checkpoints
  src/http.ts           Bounded streams, SHA-256, constant-time digest comparison, timeouts
  src/types.ts          Environment, limits, identities and errors
  test/                 HTTP/provider, integrity, quota/concurrency and verifier tests
  package*.json         Scripts, dependencies and committed lockfile
  wrangler.toml         Bindings, models and non-secret defaults
  .dev.vars.example     Secret names only
```

## Install, test and develop

Use Node 24 LTS. Supported engines are Node ^22.12, ^24, or >=26, matching the installed toolchain.

```sh
cd worker
npm install
npm run typecheck
npm test
cp .dev.vars.example .dev.vars
npm run dev
```

Fill `.dev.vars` with development provider keys and app/verifier secrets. Set `APPLE_VERIFIER_URL` to your trusted HTTPS Apple verification service. Without it, protected routes intentionally return `503 VERIFICATION_UNAVAILABLE`; health remains usable. There is no production bypass or client-selectable Pro flag. Unit tests inject a verifier in-process; they do not call Apple or AI services. `wrangler dev` uses local bindings by default; never add `--remote` with production credentials casually.

```sh
curl http://localhost:8787/v1/health
```

Do not commit secrets, raw images, transcripts, assertions, receipts or `.dev.vars`. Provider keys are server-side only. The shared app secret ships in the app and is only a preliminary abuse gate; App Attest is the actual device verification boundary.

## Deploy (operator steps; not deployed by this task)

1. Authenticate to your Cloudflare account and create the KV namespace:

   ```sh
   npx wrangler login
   npx wrangler kv namespace create QUOTA_KV
   ```

2. Replace `REPLACE_WITH_QUOTA_KV_NAMESPACE_ID` in `wrangler.toml`. The `QUOTA_COORDINATOR` SQLite Durable Object binding and v1 migration are already declared. Do not delete coordinator state to reset usage. Durable Objects may incur account-specific charges.
3. Configure `APPLE_VERIFIER_URL` as HTTPS. Deploy a trusted verifier implementing the contract below, with registered bundle/team IDs and allowlisted Monthly/Annual Pro products. No Apple signing keys are included in this repository.
4. Set production secrets individually:

   ```sh
   npx wrangler secret put GEMINI_API_KEY
   npx wrangler secret put OPENAI_API_KEY
   npx wrangler secret put APP_SHARED_SECRET
   npx wrangler secret put APPLE_VERIFIER_SECRET
   ```

5. Validate and deploy:

   ```sh
   npm run typecheck
   npm test
   npx wrangler deploy --dry-run --outdir dist
   npm run deploy
   ```

Use separate Worker names, namespaces, verifier environments and keys for staging/production. Configure Cloudflare edge/WAF rate limits for unauthenticated traffic in addition to the in-Worker controls. Monitor sanitized error rates, provider costs and quota-service failures; this code deliberately logs no request content or secrets. An authenticated staging smoke test with actual provider responses and Apple credentials is required before production rollout.

## Request contract for Phase 3B

All parse requests require:

| Header | Value |
|---|---|
| `X-App-Secret` | App shared secret |
| `X-Device-ID` | UUID registered and bound to the device's attestation key by the verifier |
| `X-App-Attest` | Encoded assertion/challenge envelope accepted by the verifier |
| `X-StoreKit-Entitlement` | Optional signed StoreKit 2 entitlement JWS (Monthly/Annual Pro); never a plain tier |
| `Content-Type` | `application/json` or vision-only `multipart/form-data; boundary=...` |

Use a fresh assertion per request. Bind the exact raw UTF-8 JSON bytes or multipart bytes (including boundary) to SHA-256 before signing, plus device ID, method and path. Do not serialize the body again after signing. App Attest enrollment and challenges belong to the trusted verification service; Phase 3B must integrate that service before protected APIs can be used.

### `GET /v1/health`

Public, no quota charged:

```json
{"status":"ok","service":"lifebar-worker","timestamp":"2026-12-04T00:00:00.000Z"}
```

### `POST /v1/vision/parse`

JSON:

```json
{
  "imageBase64": "CANONICAL_BASE64_WITHOUT_DATA_URL_PREFIX",
  "mimeType": "image/jpeg",
  "locale": "en-US",
  "timezone": "America/New_York",
  "localOcrHint": "Milk EXP 2027-01-31"
}
```

Only JPEG, PNG and WebP are allowed; byte signatures must match MIME. The total HTTP body is capped at **4 MiB**, including JSON/base64 or multipart overhead; decoded images at **3 MiB**. Downsize/compress images before sending. Base64 overhead makes the practical maximum image slightly less than 3 MiB in JSON. Content-Length is checked early, and streamed bodies are counted even without it. Request upload reading is bounded to 5 seconds. Compressed request bodies are rejected.

Multipart uses exactly one binary `image` field plus optional text `locale`, `timezone`, `localOcrHint`. Duplicates and unknown fields are rejected. Metadata limits: OCR 16,000 characters, locale 2–40 characters, valid IANA timezone (default UTC). Receipt taxes, discounts, subtotals, totals and payment rows are excluded. `documentType` is `products`, `receipt`, `handwritten`, `whiteboard`, `packaging` or `unknown`.

Response example:

```json
{
  "data": {
    "documentType": "packaging",
    "items": [{
      "name": "Milk", "quantity": 1, "category": "food",
      "storageLocation": "Fridge", "priceUSD": null, "cycleDays": null,
      "dateSource": "printed_expiry", "expiryDate": "2027-01-31",
      "purchaseDate": null, "dateEvidence": "EXP 2027-01-31",
      "uncertainFields": [], "needsReview": true
    }]
  },
  "meta": {"providerUsed":"gemini","requestId":"UUID"}
}
```

All item keys shown above are required, including nullable keys. `category`: `food|gear`; location: `Fridge|Freezer|Pantry|Cosmetics|Household|Other`. Quantity is positive; `priceUSD` is the total batch value, not per-unit price (null if currency/value is uncertain); cycleDays is a positive integer or null. At most 50 rows. Unknown fields and invalid dates fail schema validation, triggering fallback.

**Date provenance is mandatory:**

| `dateSource` | Invariant |
|---|---|
| `printed_expiry` | Valid ISO expiry + literal expiry-label evidence, no purchaseDate. Preserved only if supplied OCR contains the same quoted label and ISO date; always needs review. |
| `receipt_purchase` | Purchase date + literal evidence, never an expiry. Without matching OCR it is cleared; always needs review. |
| `estimated` | Explicit estimate; requires review, never a purchase date. |
| `none` | Both dates null. Candidate date text may remain as evidence for review. |

The server **does not verify image pixels independently** and cannot prove that client OCR is genuine. Model-only printed-date assertions are cleared (`dateSource=none`, null dates, needsReview=true), not silently promoted to facts. Ambiguous/non-ISO printed dates require user review; do not guess their locale interpretation. OCR-corroborated dates are still proposals, not verified food-safety facts. Any uncertain fields force `needsReview=true`. The iOS review screen must require user acceptance before committing extracted data.

### `POST /v1/nl/parse`

```json
{
  "text": "Finished 1 milk, threw away the strawberries, moved beef to freezer, and bought 2 cartons of eggs",
  "timezone": "Europe/London",
  "inventory": [
    {"id":"00000000-0000-4000-8000-000000000001","name":"Milk"},
    {"id":"00000000-0000-4000-8000-000000000002","name":"Strawberries"},
    {"id":"00000000-0000-4000-8000-000000000003","name":"Beef"}
  ]
}
```

Text: 1–8,000 characters; max HTTP body 128 KiB. Inventory defaults to empty and allows up to 200 unique UUID/name pairs only. Include batch-specific names where possible. No quantities, prices or personal data are needed for disambiguation. Output:

```json
{
  "data": {
    "operations": [{
      "operation":"Consume",
      "targetId":"00000000-0000-4000-8000-000000000001",
      "targetName":"Milk", "quantity":1,
      "requiresConfirmation":true,
      "clarification":"Confirm the batch and partial quantity before applying this change."
    }],
    "requiresConfirmation":true,
    "clarification":"Confirm the batch and partial quantity before applying this change."
  },
  "meta":{"providerUsed":"gemini","requestId":"UUID"}
}
```

The model is instructed to return **all intents** (the four-intent example should return Consume, Discard, Update and Add). The example response shows the first operation's exact shape, not the full expected multi-intent result. At most 20 operations:

| Operation | Fields in addition to confirmation fields |
|---|---|
| `Add` | `item`: same complete item schema as vision |
| `Update` | `targetId: UUID|null`, `targetName`, `quantity:number|null`, nonempty `changes` |
| `Consume`, `Discard`, `Reset` | `targetId: UUID|null`, `targetName`, `quantity:number|null` |
| `Query` | `query:string` |

Every operation includes `requiresConfirmation:boolean` and `clarification:string|null`. Update changes may contain only `name`, `quantity`, `storageLocation`, `isFrozen`. Moving beef to the freezer is an Update. Date-bearing NL Adds cannot assert printed provenance without an image/OCR review; printed/receipt claims are cleared.

Unknown, mismatched or duplicate-name targets have `targetId=null` and require clarification. Explicit bulk-deletion language also requires confirmation, and there is no Delete operation. **Consume, Discard and Reset always require confirmation**, even for unique matches. Partial quantities require review; Phase 3B must not turn a partial-quantity proposal into whole-batch deletion. The backend never executes these operations. It cannot guarantee semantic correctness of a model's plan: show the plan for review and run accepted operations through the existing iOS operation/Undo engine.

## Quota, billing semantics and failures

| Tier | Vision/month | NL/month |
|---|---:|---:|
| Free | 5 | 10 |
| Pro Monthly / Annual | 100 | 300 |

Same quotas for both Pro billing periods. No credit packs. Tier comes only from the verified Apple result. Usage is per verified device, endpoint and **UTC calendar month**; timezone input cannot move the quota window. Upgrading/downgrading does not reset usage. Stable device/key binding and anti-reenrollment controls are the verifier's responsibility.

Every response, including errors and health, has `X-Quota-Remaining`, `X-Quota-Limit`, `X-Quota-Reset` (UTC ISO timestamp), `X-Request-ID`, and `Cache-Control: no-store`. Before a verified identity/endpoint is known (health, bad auth, IP throttle), quota values are `0/0`; they are not a claim that a device exhausted its plan. Verified validation failures return current remaining quota without charging. Accepted parsing attempts reserve **one** use before provider work; failover does not charge again. Provider failure, disconnect or an infrastructure failure after a durable reservation does not refund it. This prevents retry abuse; clients should not automatically retry failures without user intent.

Per-IP burst: 30/minute using Cloudflare's edge IP only; per verified device: 10 accepted parse reservations/minute shared across endpoints. KV keys are `quota:v1:<SHA256-deviceId>:YYYY-MM`, with vision/NL counters and TTL through the following month plus seven days. A Durable Object per device makes reservations atomic across locations. KV checkpoints are coalesced at a minimum 1.1-second interval; alarms flush pending checkpoints and retry failures. DO storage is authoritative, so a delayed KV mirror does not permit overspending. Do not delete DO state; a disaster recovery from KV can lose unflushed usage. Inactive DO storage is cleaned after 45 days. IPs are hashed and no raw request content is persisted.

Errors are `{ "error": { "code": "...", "message": "...", "requestId": "UUID" } }`:

- `400 INVALID_REQUEST / INVALID_IMAGE`: malformed JSON/schema, invalid metadata or image encoding.
- `401 UNAUTHORIZED / ATTESTATION_REQUIRED / ATTESTATION_FAILED`: auth/device verification failed.
- `404 NOT_FOUND`, `405 METHOD_NOT_ALLOWED`, `408 REQUEST_TIMEOUT`, `413 PAYLOAD_TOO_LARGE`, `415 UNSUPPORTED_MEDIA_TYPE`.
- `429 QUOTA_EXCEEDED / RATE_LIMITED`: quota headers and `Retry-After` seconds indicate retry timing.
- `502 AI_UNAVAILABLE`: providers failed/timed out/returned invalid output. Upstream bodies and secrets are never returned.
- `503 VERIFICATION_UNAVAILABLE / QUOTA_UNAVAILABLE / AUTH_UNAVAILABLE`: fail-closed infrastructure/configuration failure.

## Providers and trusted Apple verifier

`AIProvider.generate` accepts endpoint, data context, optional image, and an AbortSignal, returning raw JSON text. Primary Gemini uses `gemini-3.5-flash-lite`; fallback OpenAI uses `gpt-4o-mini`. Model names remain configurable via `PRIMARY_MODEL` and `FALLBACK_MODEL`. Gemini requests contain only user turns plus separate system instructions, and use `responseMimeType` / `responseJsonSchema` generated from the strict Zod output contracts. They do not send sampling controls (`temperature`, `top_p`/`topP`, `top_k`/`topK`, `candidate_count`/`candidateCount`) or prefilled model turns. Cross-field/date-evidence refinements remain enforced by server-side Zod validation. OpenAI fallback configuration is unchanged. Each attempt defaults to 5s (max 6s), with an overall **AI stage** budget of 12s. Upload (5s) and Apple verification (2.5s) have separate bounds. Timeout races still finish if a mock/upstream ignores abort. Strict JSON/schema failure, network failure, 429, 408 and 5xx fail over once; other upstream 4xx fail without retry. No backoff loop or repeated model billing. Responses include `providerUsed` (`gemini|openai`).

`RemoteAppleVerifier` POSTs to configured HTTPS `APPLE_VERIFIER_URL`, authenticated with `APPLE_VERIFIER_SECRET`. Request JSON:

```text
{deviceId, bodyHash, method, path, now, assertion, entitlement}
```

`bodyHash` is SHA-256 of the exact raw body (hex); `now` is UTC ISO. The service must validate Apple certificate chains/signatures, Team ID and `com.leisir.lifebar`, attestation environment/enrollment, challenge freshness, signed request binding and assertion counters/replay protection. It must independently verify StoreKit JWS certificates, bundle/product allowlists, expiration, revocation and environment, mapping eligible Monthly/Annual subscriptions to Pro. **Merely decoding a JWS is not verification.** Trust the assertion's registered device binding, not a caller-supplied UUID. No entitlement or expired entitlement means Free, never self-declared Pro.

Expected authenticated response:

```json
{"deviceId":"00000000-0000-4000-8000-000000000001","appId":"com.leisir.lifebar","attested":true,"tier":"pro","validUntil":"2027-01-01T00:00:00Z"}
```

Free uses `tier:"free", validUntil:null`. The Worker validates that response and downgrades expired/null Pro validity to Free. Missing verifier, invalid responses and service errors fail closed. This repository provides the integration seam and tests, **not a live Apple verification service**; deploying/configuring that trusted component is a production prerequisite.

## Verification scope

Unit tests mock provider HTTP and KV, and execute the real routing, schemas, quota coordinator and provider adapters. They cover timeout/HTTP/schema failover, grounded date integrity, six operations/multi-intent plans, ambiguity/bulk/partial confirmation, Free/Pro caps, UTC rollover, concurrent reservation serialization, burst limits, KV checkpoints/recovery, payload limits and the Apple verifier trust boundary. They do not establish real Apple/provider interoperability or production Cloudflare latency; run staging integration checks before rollout.


Phase 3A setup verification (2026-12-04): `npm install` completed; `npm run typecheck` exited 0 with no diagnostics; `npm test` passed **73/73 tests in 4 files**; `npm audit --audit-level=high` reported **0 vulnerabilities** after upgrading to patched Zod 4.6.7; Wrangler 4.171.0 `deploy --dry-run` bundled successfully (no deployment or live service calls). The dry run used task-local Wrangler config/log paths because the sandbox restricts home-directory writes. It emitted only the environment's proxy notice.

Gemini 3.5 compatibility verification (2026-12-04): `npm run typecheck` exited 0 with no diagnostics; `npm test` passed **76/76 tests in 5 files**. New request-contract tests cover both endpoint schemas, omitted sampling controls/model prefill, and `PRIMARY_MODEL` overrides. Upstream HTTP calls are mocked; no live model request or deployment was performed.
