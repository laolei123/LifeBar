# Project status — V1 usability optimization

Updated 2026-12-12. CURRENT_TASK.md at 47748a1 assigns focused optimization of reviewed V1 source 7c338aa. Continuous in-scope work and safe development-branch synchronization remain authorized. REVIEW_REPORT.md is independent; no runtime/release acceptance is granted by implementation or Git synchronization.

## Delivered source stages

- 2dfedf845e9769322d233cc8f88360e9d8fb4bc9: default Shopping tab; separate At home/Purchases; global input/import; secondary settings/themes/Pro. Native editable voice results, deletion/Undo and retry identity protection. Fixed checked items also appearing pending.
- 08b7728232beeaa75379af0ccab22ba7c65d5d37: additive workspace purchase headers/total-only recording, grouped corrections/confirmed deletion/Undo, known header total counted once, partial coverage/separate currencies, explicit receipt-link/merge primitives. Inventory/LifeBars remain independent. General structured-model contract extended; offline grammar unchanged.
- dce067e26a3baa64158b4fb1ab8ecb5892482a16: receipt page replace/reorder/source Undo, retained OCR/image evidence, conservative printed-field extraction and total check, same/separate/later reconciliation. Camera/Photos/screenshots/Files/file Open In/text paste source routes; no universal share extension/arbitrary other-app data access.
- Containing commit: ordinary shared-list automatic publish and visible/foreground polling, bounded retries/offline preservation, explicit conflicts/exact bulk confirmation and lost-response readback. Browser page retains unsaved edits and updates when idle. Existing permission/revision/Undo backend reused; no deployment performed. Exact current SHA is verified after push and supplied in the final response.

Existing product functionality remains in source: stock/list-only use, expiry/replacement LifeBars and optional reminders/widget, strict identical-product price comparison, recorded monthly/yearly spending, suggestions, static exports/printing, editable web lists, Free allowance and StoreKit monthly/yearly purchase/restore flows. These are source-integrated, not blanket runtime-verified features. Existing SwiftData entities/IDs, assets/evidence, historical workspace/log compatibility and common Undo remain; no destructive migration or new local database entity.

## Actual evidence

219 current local tests pass: 124 Worker, 57 portable deterministic core, 38 benchmark-tool tests. TypeScript, existing static/schema/contract checks, Swift grammar for 64 files and browser-script syntax pass. Wrangler local dry-run bundle passes. Source comparison confirms interpret() unchanged from 7c338aa. Security review is local pattern/history/diff inspection, not a guarantee from an external scanner. No secrets/private household examples included.

139 Swift XCTest methods are inventoried but NOT run. No Swift compiler, Xcode, XcodeGen, Simulator or owner Mac is available. UI compilation/accessibility/one-handed/dark-mode behavior, actual device speech/OCR/camera, long real receipts/import routes, exports/print, reminders/widget delivery, disk migration/reopen and StoreKit sandbox remain unverified. Backend memory-storage tests are not deployed two-client browser/native acceptance.

## Blockers and next

- Real inference calls: 0; no model accuracy/winner/token-cost/latency result. Current incremental paid budget is USD 0, superseding the earlier USD 10. Exact provider/project/model no-charge eligibility without paid spillover must be established before any inference. Do not use the historical paid runner. Secure keys are still absent; no chat/source/log key entry.
- Release needs actual Worker bindings/deployment and trusted App Attest/StoreKit verification plus secure app-credential provisioning, Apple team/products/prices/trial/legal settings and Mac/iPhone access. No permissive auth bypass, account purchase, deployment or paid request performed. AI production flag remains false.
- Independently review these concrete changes and resolve observed build/runtime/core-flow issues once real/native service access is available. Do not add unrelated features, architecture or a new benchmark framework. Missing live prerequisites block those acceptance checks, not independent fixes within CURRENT_TASK.md.
- Only feat/household-shopping-assistant is synchronized. No main merge, force push or branch deletion. Final response reports the remote/local SHA readback; the containing report is written before that push.
