# MVP provenance addendum

Only time-based Expiry/Cycle calculations are active. Quantity/usage evidence remains compatibility data. The small offline category dictionary uses `localRule / estimated` evidence and is correctable; it is not general AI recognition. Cloud results cannot claim local-rule authority. Missing manufacturer dates are never supplied by this dictionary or command parser.

User dates/reminders, manufacturer labels, estimates/windows and unknown timing are separate. Completion observations distinguish actual known dates from dates merely recorded on return. `noLongerPresent` is not proof of consumption, utilization, waste or financial savings. Future monetary summaries need verified price, currency, outcome and applicable period; do not label estimated or counterfactual amounts “money saved.”

The existing evidence/trust rules below continue to apply. Photo/receipt/Worker DTO translation is integration work, not a shipped recognition claim.

## Evidence rules

| Verification | Meaning | Presentation contract |
| --- | --- | --- |
| verified | Evidence meets local validation rules and has user confirmation or a referenced authoritative resource | Solid progress only when the calculated inputs support it |
| estimated | User approximation, local historical estimate, AI estimate or applicable guidance window | Explicit estimate/range; softer presentation |
| needsConfirmation | Unresolved date, unverified extraction or ambiguous source/association | Save now, surface meaningful uncertainty, do not use as verified timing |
| unknown | No usable evidence/value | Neutral placeholder; no percentage or invented date |

Sources are printed product information, user, manufacturer, official guidance, barcode, historical estimate, AI estimate, legacy and unknown. Evidence records source reference, observed text, optional OCR quality and actual local confirmation. OCR quality alone never verifies a date. Historical/AI/legacy/unknown information cannot be upgraded to verified by setting a confidence/confirmation flag.

Verified printed dates require observed text and user confirmation in this architectural baseline. Manufacturer/official verification requires a reference or local user confirmation; production resource adapters must verify those references against a real installed resource. A string that merely looks like a reference is not a live source integration.

The cloud boundary rejects verified claims and forged user-confirmation flags across **all** evidence fields. It also rejects self-asserted manufacturer, official, barcode, historical or legacy authority. Cloud printed-label proposals must require confirmation. Cloud responses cannot masquerade as manual entry, inject stored image references/sample records, or replace a complete existing snapshot. Metadata patches append new evidence and preserve existing dates; targeted operations change quantity, storage or lifecycle facts through the engine. Local/manual full-record correction remains possible and is logged.

`InputProposal` is an internal domain contract, not a claim of compatibility with the separately developed Worker HTTP DTOs. Future native/Worker adapters must translate their schemas into this contract, resolve local IDs, carry original evidence and minimize transmitted information. No AI provider receives a database context. Batch destructive/ambiguous actions require local confirmation. Clear additions may retain unresolved date fields without blocking the name-only save.

Safety-sensitive products reject generic AI/historical replacement recommendations. Contact lens/sunscreen presets provide no expiry or replacement date. Verified product instructions, applicable official/manufacturer guidance or explicit user input are required. Privacy sensitivity is separate; passports, documents, medical details and household images should stay local unless the user gives informed consent. Consent detection/UI, deletion of server data, and production privacy disclosures remain integration work; no real cloud transport is enabled here.

Storage guidance matches an exact product identifier, storage condition and known opening state. It yields an estimated range with a source reference and never changes original printed dates. Unavailable/ambiguous guidance returns no recommendation. Product-specific guidance and food safety must not be inferred from remaining progress.

Examples: “Product date recorded.” / “Estimated replenishment window.” / “Saved. Usage period not yet determined.” A reached Use By date remains explicit; the default calm presentation must not hide it behind a frozen badge or reassuring empty state.
