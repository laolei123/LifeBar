# Project status

Updated: 2026-12-12. Current stage: continuous V1 delivery; stock metadata, independent purchase finances, price comparisons, recorded-spending and explicit duplicate merge source implemented; portable checks pass; native/runtime and actual AI acceptance blocked. New LLM entry remains disabled. No product/release acceptance.

- Starting synchronized/reviewed baseline: 910ba407d6ee6247bf109a2be8eef6e42c6ca718. This stage's exact SHA is the containing development commit; completion reply provides verified GitHub/local SHA and link.
- Owner accepted prior GitHub synchronization/source review and authorized MVP implementation plus standing safe development-branch pushes. Rules are persisted in AGENTS.md. ChatGPT reviews/accepts; Codex implements/tests/fixes. No main merge/force push/deletion.

| Area | Actual state |
| --- | --- |
| Purchase vs stock/LifeBar | Portable executor writes purchase records only; no automatic stock or lifecycle. Existing stock/date/assets/history retained; no new entity/schema. Legacy Quick update bridge updated in source, native execution pending |
| Direct native corrections | Shopping/purchase add/edit/delete/Bought, optional metadata clearing, stale editor guard and common Undo source integrated outside AI flag. Existing inventory/LifeBar editor/completion plus undoable removal retained. Native UI uncompiled |
| Structured AI context | Relevant bounded historical purchase IDs support correction/query; purchases cannot be stock targets. Local contract tests pass; real provider understanding unmeasured |
| Offline basics | Existing local writer/manual/lifecycle paths preserved; new shopping/purchase path requires no network in source. Device/offline runtime still unverified |
| Verification | 114 Worker + 41 portable reducer + 38 benchmark-tool tests pass (193 total local tests). TypeScript/static/60-file Swift grammar checks pass. 138 Swift XCTest methods exist but none executed here |
| Real Gemini/OpenAI comparison | 0 calls. Discovery and paired benchmark preflight BLOCKED: keys, candidate IDs and verified prices missing. USD 10 total already approved; one shared ledger, no mock accuracy/winner |
| Mac/iOS | Owner has no Mac currently; Linux has no Swift/Xcode/XcodeGen/Simulator. No compilation, Swift XCTest, disk migration or physical-device voice test |
| Release-critical lifecycle | Per-batch expiry and automatic expiration/replacement LifeBars remain mandatory and source retained; refresh/migration/runtime gates not yet verified |
| Other MVP work | Camera/library/handwriting/PDF/text/CSV/Open In/paste and editable multi-page receipt draft source are now integrated, along with real gated multimodal provider transport. Hardware/OCR quality and actual API remain unverified. Selected-list text/CSV/PDF/image sharing/printing, grounded optional suggestions, UserNotifications scheduling and a WidgetKit extension are source-integrated; all native runtime remains unverified. Editable web collaboration and StoreKit are next. Stock metadata/optional purchase prices, strict comparison, recorded totals and explicit merge are source-integrated, not native-runtime accepted |

The 300-case comparison retains the same utterances; 20 purchase-containing expectations now assert history-only records under the owner's explicit rule. Those local oracle checks are not model results. Original exposed 550/failed V1 heldout and known-data local metrics remain historical, not new acceptance.

Next: secure server key configuration and current model/rate verification, actual paired comparison within USD 10; obtain Mac access and run existing build/XCTest/migration/device commands in parallel. Continue the owner-authorized V1 modules without per-feature pauses, without adding architecture/test frameworks. Independent review still gates acceptance/release. README contains actionable setup commands; DEV_REPORT.md contains this stage's precise limitations. Independent REVIEW_REPORT.md is untouched.

This is a pre-push snapshot; each complete stage is safety-reviewed, committed, normally pushed only to feat/household-shopping-assistant, and remote SHA checked against local HEAD. The completion reply supplies the actual read-back result. Continuous in-scope development is authorized; release, extra costs, destructive migration and scope expansion are not.

Capture stage: no default quantity/category/storage invented; original OCR/pages and protected image evidence retained. Explicit overlap toggle and stable receipt-line fingerprints guard duplicates. New optional draft fields preserve existing decoders; no new database entity. See DEV_REPORT.md for exact limitations.

System surfaces stage: real native APIs and WidgetKit target are present, using the existing lifecycle engine and protected projections only. No API key, paid request or service deployment was added. Details/limits are in DEV_REPORT.md.
