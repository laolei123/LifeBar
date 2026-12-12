# Development report — V1 history, stock and recorded purchase reporting

Date: 2026-12-12. Starting synchronized baseline ba7f6a12d6c5a8da40c98b0b9ffc897b80982491. Continuous delivery is now authorized in CURRENT_TASK.md/AGENTS.md; independent review/release acceptance remains separate.

- Added optional merchant, currency, integer minor-unit unit price/paid amount and purchase date to existing purchase JSON. No new entity/schema or invented totals. Native purchase editor supports editing/clearing these fields.
- Added direct inventory quantity/unit/brand/spec/location/qualitative-state editing and location filtering. Unconfirmed edits retain old confirmation time and show estimated/unknown evidence; date/LifeBar evidence is preserved.
- Added monthly/yearly actual recorded item totals, separate currencies and excluded unknown-date/amount counts; no price-times-quantity amount is silently invented.
- Added strict recorded price comparisons requiring matching name/brand/specification/unit/currency and known unit price/date. Unknown identity is not treated as identical.
- Added simple cross-source duplicate candidates and explicit keep-first one-tap merge. Amounts are never summed; source evidence and full Undo are retained. Ambiguous candidates are not auto-merged. Pending ambiguous records remain visible until user resolves them.
- Extended structured purchase metadata extraction/validation without expanding offline NLU rules. No direct model database access.

Executed: 111 Worker tests, 35 portable reducer/report tests, 38 benchmark-tool tests pass (184 local tests). Worker TypeScript, existing static/schema checks and Swift grammar parsing pass (52 files, 138 XCTest methods inventoried, not run). Native UI/Decimal formatting are source-only, not SDK compiled or device verified. Real semantic API calls remain 0; keys/models/pricing absent. Owner has no Mac; build/migration/device/StoreKit gates remain open. AI entry stays disabled.

Standing safety review, commit, development-branch push and final SHA read-back apply. No main merge/force/deployment or extra spend. Next authorized stage proceeds immediately: selective camera/Vision reuse, photo/text/app import and receipt drafts, followed by exports/reminders/widgets/sharing/subscriptions. No new architecture/report framework.
