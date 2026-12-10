# New independent acceptance — not yet executed or claimed

Status: BLOCKED, not a newly achieved benchmark. The owner/reviewer must supply a new independent set after final live model selection and prompt/business-rule freeze. The implementation agent's known dialogue and old 550 sentences are explicitly ineligible. No fresh blind result exists in this task.

## Required data and provenance

Use separately authored/reviewed cases with explicit structured initial records and independent expected results. Do not copy exposed utterances or paraphrases of a known case and call them blind. At least 100 each of simple, brand_spec, complex and core groups; include compound brands, multiple batches/units, historical observations, genuine multi-turn correction, ambiguity, unauthorized/bulk actions, network/replay and variant collisions. Prefer additional independent real speakers rather than counting five paraphrases as five independent users. Each case has id, category, utterance, expected_intents and fixture (list, inventory, expectedList, expectedInventory, entities, and optional independent response/date/permission assertions). Preserve null unknowns and list/batch IDs. The prose-only original setups are insufficient without reviewed deterministic fixtures.

The supplied acceptance runner checks exact exposed-utterance exclusion and a reviewer-attested dataset hash. These checks cannot prove independent authorship or semantic scenario independence; the reviewer must attest it. No new set has been fabricated by the implementation agent to pass its own code.

## Freeze and run

After real provider comparisons, provide a model-selection record with provenance LIVE_PROVIDER_HTTP, realAPICalls > 0 and selectedPrimary. Record both actual model IDs, official pricing source/date, actual token records, prompt version, context limits, backend/contract/reducer/client/transaction source hashes, and scorer. Seal once using worker/scripts/seal-acceptance.mjs; it refuses missing selection evidence and refuses overwriting an existing seal. The text runner verifies its frozen text-core files/model IDs and the dataset hash. iOS signing/build/disk schema and device artifacts need their own freeze and acceptance beyond this portable runner.

Use live-benchmark.mjs --acceptance=<new-jsonl> --seal=<new-seal> with approved server keys/pricing/budget. It never substitutes offline/mock responses in AI modes. Any post-freeze change needs a new freeze and a new still-unseen acceptance set. Failures remain in the denominator and full reviewed diagnostics are retained. No acceptance run is allowed merely because fixtures or a stub exist.

## Gates and reporting

- Simple procurement final correctness >=99%.
- Product brand/specification correctness >=98%.
- Complex multi-task correctness >=95%.
- Core final execution correctness >=98%.
- Serious inventory errors, unauthorized batch deletion and duplicate inventory: zero.
- Separately report deterministic safety rejections, appropriate/unnecessary clarification requests, unavailable calls and unfinished operations. Do not optimize accuracy by refusing everything.
- Report acoustic transcription and full audio -> API -> native state latency separately from text -> model -> reducer measurements. Test multiple US-English speakers, speech rates, pauses, accents, kitchen noise, permission denial and interruptions. No such audio was collected here.

The portable runner is only part of release evidence. Actual authenticated Worker/Durable Object operation, verifier replay checks, network retry behavior, Swift compilation/XCTest, copied-store migration/reopen/rollback, App Group updates and physical devices are separate required gates. Feature flag remains false until all are satisfied and explicitly accepted.
