# MVP comparison preparation — verification

Date: 2026-12-12 UTC. Starting commit f0ddec1a7d6d0d81a253d28601556f5821766397 on feat/household-shopping-assistant; working tree initially clean, branch two local commits ahead of its remote tracking reference. No fetch/push/deployment/branch merge was performed. This scoped candidate changes test tooling and planning only, not Swift, schemas, Worker business code, prompt, deterministic reducer or feature flag.

| Command / check actually executed | Outcome | Evidence type |
| --- | --- | --- |
| `node tests/voice/mvp-benchmark.test.mjs` | 38 passed, 0 failed | Executed local Node unit/fixture tests, no semantic model calls |
| `npm --prefix worker test` | 108 passed, 7 files | Executed Worker unit tests; mocked transport is not AI evidence |
| `node tests/voice/engine.test.cjs` | 20 passed | Executed existing local reducer/parser safety tests |
| `npm --prefix worker run typecheck` | Exit 0 | TypeScript checking of existing Worker; JS benchmark scripts checked separately |
| `node --check worker/scripts/mvp-benchmark.mjs` | Exit 0 | JS syntax check only |
| `node --check worker/scripts/benchmark-budget.mjs` | Exit 0 | JS syntax check only |
| `python scripts/static_audit.py` | Pass: 50 Swift source files, 134 XCTest methods inventoried | Static source/configuration assertions, not executed XCTest |
| `python scripts/check_phase15_contracts.py` | Pass | Static source/schema/snapshot assertions, not disk migration |
| `python scripts/check_mvp_contracts.py` | Pass | Static MVP invariants, not app behavior |
| `PYTHONPATH=/tmp/lifebar-voice-python python scripts/check_swift_syntax.py` | Grammar accepted 50 files | Tree-sitter syntax parsing, no Swift type checking/macros/SDK compilation |
| `node --experimental-transform-types worker/scripts/mvp-benchmark.mjs --max-usd=10 --budget-ledger=/tmp/lifebar-mvp-first-round.sqlite` | Exit 2 BLOCKED, zero provider attempts | Actual preflight; no key, candidate model or verified pricing; API_STATUS.json |
| Provider key/model presence and tool availability via Python `os.environ` / `shutil.which` | Provider keys/model IDs absent; node/npm/Python present; Xcode/xcodegen/Swift/xcrun unavailable | Configuration presence only; no secret values printed |
| Managed cloud environment status | Running, unrestricted network policy, empty secrets/runtime variables | Read-only configuration evidence, not actual provider access |

The first test attempt exposed truncated child stdout after immediate process exit. The runner now writes the blocked report synchronously and the test verifies its isolated temporary output file, preventing tests from overwriting a real API report. The corrected 38-test run passed. An exploratory read of nonexistent scripts/voice/run.sh failed; it was not a verification command and no script under that name is claimed executed.

## What these results establish

Budget reservations survive restart, combine both providers, round up, serialize concurrent processes and never refund unknown failures. Six concurrent test processes requesting USD 3 each can reserve only USD 9; the rest fail before any hypothetical HTTP request. Test rates/metadata are explicitly synthetic and never contribute to live AI cost/accuracy. All 300 new utterances have distinct IDs/text, valid independent initial states and explicit fixtures; no exact utterance matches the locally recovered original 550. Thirty representative reference-command checks agree with the independently handwritten assertions; these verify the test oracle, not model understanding. Wrong evidence, invented stock, bypassed confirmation and bulk deletion cannot pass those checks.

## Still blocked / not executed

Real Gemini/OpenAI semantic calls: **0**. Model accuracy, actual model latency/tokens/cost comparison, fallback quality and primary selection: **unmeasured**, not passed. API_STATUS.json retains null measurements, not mock percentages. No pricing/model compatibility is claimed verified. No live API failure/correction cases exist yet; local failure assertions are unit tests only.

No Xcode, XcodeGen, Swift compiler or iOS Simulator is installed. No iOS compilation, Swift XCTest execution, Simulator test, real SwiftData disk migration, physical-device voice, camera/OCR, App Attest, subscription sandbox, editable shared website or product E2E acceptance was executed. Existing source integration does not establish those gates. The entry stays disabled. No release acceptance or independent review is claimed.
