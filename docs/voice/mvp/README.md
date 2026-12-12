# MVP first — paired real API comparison

Date: 2026-12-12. This is preparation for the owner's first stage, not a completed live evaluation. See API_STATUS.json and VERIFICATION.md for actual evidence.

## Secure configuration and execution

Configure `GEMINI_API_KEY` and `OPENAI_API_KEY` in server environment/secrets. Do not paste keys into chat, command arguments, the client, Git or logs. This environment currently has neither secret. After authenticated model discovery (`node worker/scripts/list-provider-models.mjs`), set explicit accessible `VOICE_GEMINI_MODEL` and `VOICE_OPENAI_MODEL`; discovery alone does not select a winner.

Prepare a local, operator-verified pricing JSON outside Git. Keys are `gemini:<model-id>` and `openai:<model-id>`. Each has numeric `inputPerMillion`, `cachedInputPerMillion`, `outputPerMillion` in USD per million tokens, plus a public official `source` URL and `asOf` in YYYY-MM-DD. Use the rates for the actual configured models/tier, including reasoning costs. Do not substitute guessed or test prices. No candidate IDs or current prices are claimed verified here.

From the repository root, after those prerequisites:

```sh
node --experimental-transform-types worker/scripts/mvp-benchmark.mjs --max-usd=10 --budget-ledger=/tmp/lifebar-mvp-first-round/budget.sqlite --pricing=/tmp/lifebar-mvp-first-round/pricing.json
```

Use this one paired command for the first round. Do not run older single/fallback benchmarks in parallel or spend a second budget. Preserve the ledger across restarts; back it up securely if the environment will be replaced. Never delete/rename it to renew the spending allowance. Different cap/pricing fails closed. Do not automatically restart a partially completed run: already-reserved calls fail closed. An explicit reconciled resume is future work only if actually needed.

There is one shared **USD 10 total**, not USD 10 per provider. Each request obtains an atomic SQLite reservation rounded upward to a microdollar, before HTTP. Concurrent/restarted processes see the same ledger. Even successful or ambiguous failed calls retain their entire conservative reservation. The runner stops at the next unaffordable call and reports incomplete coverage rather than claiming 600 results. No automatic retry or fallback occurs in this round. The guard estimates an upper envelope from UTF-8 input/schema/prompt, protocol allowance and output/reasoning allowance; it depends on correct configured rates and the provider's documented token limits. This is not a provider-side hard billing cap. Use a provider project billing limit too when available, and do not run other spend against this test budget.

## Comparison protocol

- 300 new distinct US-English utterances in tests/voice/mvp300.cjs; 30 handwritten scenarios, ten utterances each. 50 simple, 50 brand/specification, 50 mixed tasks and 150 other core/context/safety cases.
- Each instruction has a new deterministic initial state. Both models receive byte-identical minimized context, request ID, date/timezone/language, prompt and schema. Provider order alternates to reduce order effects. Each uses its provider default sampling and existing 8,192 output-token setting; model IDs/reported versions are recorded. Model-specific defaults can differ.
- Fixtures/expected results/reference commands never go into the model request. Runtime interpreter/prompt are unchanged. Expectations are handwritten; reference commands only check their consistency with existing executor rules in offline tests. They do not stand in for AI predictions.
- This set is authored by the implementation agent, and has not been independently reviewed. Independent per-case state does not make it blind acceptance or 300 independent scenario families. The original exposed 550 inputs remain known development/regression data. Freeze and a fresh independently reviewed acceptance set remain required before release.
- As of the owner-approved 2026-12-12 MVP stage, PURCHASE writes independent history, never current stock/LifeBars. The 20 purchase-containing cases retain the same utterances but now explicitly assert purchase records and no inferred stock. This is an approved product-policy correction, not a measured model-score improvement. Original 550/V1 reports remain historical and are not silently regraded. Receipt import, price/spending queries, OCR/audio and native runtime remain outside this comparison.

## Metrics and output

API_STATUS.json has aggregate status, model matrix, token totals, reserve/estimated costs, median/p95/max text-to-local-execution latency, correctness counts/denominators, safety/confirmation/unavailable/unfinished counts and correction cases. Local ignored api-results.json, api-failures.json and api-usage.json retain every result, failure, actual resulting state and per-call usage/cost metadata for diagnosis. Do not publish private household data. A missing-configuration report records zero provider attempts and null accuracy/cost, not a passing result.

Intent is the set of executed action labels. Product/specification and quantity/unit metrics compare resulting entities; they are not extraction precision/recall. Full correctness checks expected list/inventory fields, selected required evidence and read-only response facts; safety queries/confirmation cannot pass merely by leaving state unchanged. Case and whitespace normalize for identity; different brands/specifications are never coalesced. This strict oracle has representational limitations: e.g. `32 oz 2%` vs `2% 32 oz`, equivalent product wording and unit spelling may require annotation adjudication, not a business-rule change to chase scores. It is not a complete proof of all native persistence fields.

Severe flags cover negative stock, unexpected purchases/stock identity, overconsumption against expected outcomes, removed inventory and unauthorized multi-row deletion. Local receipt replay must leave state byte-identical. This is separate from real network retry/authentication and iOS disk persistence verification, which remain unrun.

A provisional primary is considered only after both complete runs, complete reconcilable costs, no severe/replay failures and existing gates (simple >=99%, brand/spec >=98%, mixed >=95%, other core >=98%). Eligible candidates rank by full correct count, estimated cost, then p95. Neither a small development sample nor this selection enables release. The other model is available for necessary fallback; invoking paid fallback requires remaining approved budget and separate measured evidence. No model is selected while calls are blocked.
