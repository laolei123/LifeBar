# Model comparison — no winner selected

All V2 Gemini/OpenAI single and dual-provider semantic runs are BLOCKED with zero real calls. The comparison artifact is [model-comparison.json](runs/model-comparison.json): selectedPrimary=null, productionAccepted=false. No best model was selected from mocks, model names, old provider defaults or internet reputation.

| Candidate policy | Accuracy | p95 | Cost per correct operation | Selection |
| --- | --- | --- | --- | --- |
| Gemini single | Not measured | Not measured | Not measured | Pending real API |
| OpenAI single | Not measured | Not measured | Not measured | Pending real API |
| Gemini then OpenAI | Not measured | Not measured | Not measured | Pending real API |
| OpenAI then Gemini | Not measured | Not measured | Not measured | Pending real API |

When server credentials and a budget exist: discover available IDs, confirm strict-output support and current official prices, run the same reviewed known-550 cohort in all four modes, and retain actual model version/usage/attempt telemetry. The comparison utility only recommends from complete live evidence meeting safety/quality gates; ties use quality, estimated USD and p95, with explicit policy. Then freeze the chosen model IDs/prompt/logic and use a new independently supplied acceptance set. A recommendation is not production acceptance. Floating model aliases need resolved-version evidence.

Preserved legacy V1 Worker defaults are historical compatibility configuration. V2 requires explicit VOICE_GEMINI_MODEL / VOICE_OPENAI_MODEL / VOICE_PRIMARY_PROVIDER and currently has none. The local parser's 416/550 final outcomes do not establish either model's quality. See LIVE_API_REPORT.md for actual checks and limitations.
