# Project status — V1 usability optimization

Updated 2026-12-12. Latest owner/reviewer assignment: 47748a1, CURRENT_TASK.md. Scope frozen, continuous optimization authorized. Shopping-first navigation and native editable voice results are source-integrated in this stage; 45 core tests/static checks pass, native build/runtime not available. REVIEW_REPORT.md remains independent. No release acceptance.

| V1 module | Actual status |
| --- | --- |
| Lists and household stock | Create/select/rename/reversible archive; check off independently of purchases; editable quantity/unit/brand/spec/location/stock evidence and location filter. Portable logic tested; native UI uncompiled |
| Independent purchase history | Merchant, exact product/spec, optional unit price/paid amount/currency/date. Integer money; no stock/LifeBar inference. Direct corrections/delete/Undo source integrated |
| Core edit/delete/Undo | Existing transactional snapshots/receipts preserved; list/stock/purchase edits, merges, archive and sync use common writer. Pre-save capture row Undo added. Native disk/runtime still unverified |
| Photo/library/handwriting/text/app import | AVFoundation/Photos/Vision, protected recoverable drafts, PDF/text/CSV/Open In/paste and real gated multimodal provider path. No actual image/device/model quality claim |
| Multi-image receipts | Ordered source pages, explicit boundary-overlap option, editable lines, original evidence retained. Raw line amounts do not become invented paid totals. Local parser is basic; real AI receipt acceptance pending |
| Basic dedup/merge | Stable source/event/line fingerprints plus explicit cross-input merge preserving evidence. No complex automatic matching. Known-document reinterpretation fails closed |
| Historical price comparison | Strict matching known name/brand/spec/unit/currency + recorded unit price/date; unknown variants excluded. Portable tests pass |
| Monthly/yearly recorded spending | Actual recorded paid item totals only; currencies separate; unknown date/amount excluded; date-only months stable. Merge/Undo changes totals consistently |
| LifeBars/reminders/widgets | Existing expiry/replacement engines retained. Native optional scheduling and WidgetKit/App Group target added; no device delivery/timeline or migration proof |
| Static and editable list sharing | Text/CSV/PDF/image/print source + permissioned editable web backend/native publish/refresh/revoke. Free basic collaboration. Backend unit tests pass; not deployed or browser E2E verified |
| Basic smart suggestions | Grounded recorded low/out and repeat-purchase ideas; adopt as plan, dismiss/ignore/Undo, never current-stock claims |
| Trial / monthly/yearly Pro | StoreKit source flow + independent server-verified allowance readback. Actual products/prices/Apple verification/provisioning/legal configuration missing; no billing/subscription acceptance |

## Evidence

120 Worker + 45 portable core + 38 benchmark-tool tests pass (203 local tests). TypeScript/static contracts and Swift grammar for 64 files pass; 139 XCTest methods inventoried, not executed. Shared-page JS syntax and Wrangler local dry-run bundle pass. No actual cloud deployment/migration, live website/Apple/provider interoperability or iOS build/runtime.

Stages already verified on GitHub: 0a0cdd3 (purchase/stock/reporting), 2def66f (capture/import), 6712bda (exports/suggestions/system surfaces). Current web/StoreKit/data-safety stage is the containing commit; exact final SHA is read back after push. All source stages preserve existing entities, IDs, evidence/assets/history and non-destructive compatibility. No sensitive user material or API key is included; no main merge/force/deletion.

## Release blockers / next

- Real semantic calls **0**: configure secure Gemini/OpenAI secrets and establish exact no-charge project/model eligibility before any inference; do not run the historical paid paired runner (USD 0 incremental paid budget). No mock accuracy or winner.
- Owner has no Mac; environment lacks Swift/Xcode/XcodeGen/Simulator. Compilation, Swift XCTest, backed-up disk migration/reopen, physical voice/OCR, widgets/notifications and subscription sandbox remain mandatory.
- Online shipping needs deployed Worker bindings plus a trusted App Attest/StoreKit verifier and secure app-proxy credential provisioning. No insecure bypass or pretend working service.
- Owner must supply actual Apple team/App Store product/pricing/trial/legal settings and service/account access before release. No fee/deployment/account purchase was incurred or authorized by source completion.
- Continue independent source review/fixes and live acceptance when prerequisites arrive. Within-scope independent work is authorized without repeated confirmation; major security/product decisions, destructive migration or extra cost still require owner input. The new AI entry stays disabled until release gates pass. REVIEW_REPORT.md remains independent.

## Optimization progress

- P0 navigation/results: source integrated; default shopping, separate stock/history, global input, secondary settings, native direct result correction and retry protection. Checked-row duplication fixed. Dynamic Type/VoiceOver/dark-mode/one-handed behavior uses native controls but still requires device validation.
- Purchase totals: source-integrated optional transaction headers, grouped native editing, total-only structured plans, no header/line double counting, partial coverage and explicit link/merge primitives; 213 local tests pass. Receipt review source now supports targeted page replacement/reorder/source Undo, conservative printed fields/total checks and same/separate/later reconciliation. Pending: automatic web-list sync and live/native acceptance.
- Current optimization checks: 45 portable core tests and static/schema/Swift grammar pass. Historical 203-test delivery baseline above is not a claim that all were rerun for this UI stage. One new XCTest written, not run.
- Provider inference calls remain 0. No-charge project/model eligibility must be explicitly established before any inference; earlier USD 10 allowance is superseded. No deployed service or native runtime acceptance.

- Receipt optimization checks: 57 core + 122 Worker tests executed/pass; printed examples are synthetic, not OCR accuracy. Actual Photos/Camera/Open In/long-receipt interactions still require Mac/iPhone and representative real receipts. No universal share extension or arbitrary other-app data access exists.
