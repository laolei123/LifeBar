# LifeBar product scope — Phase 0

Status: product direction clarified by Phase 0B on 2026-12-07 and the owner's MVP-first assignment on 2026-12-12. The latest assignment authorizes the bounded MVP below, beginning with real API validation; the original audit is historical. Scope documentation is not a claim of implemented behavior.

LifeBar is a voice-first AI Household Shopping Assistant. Its primary job is to turn household language into useful shopping lists and maintain just enough inventory knowledge to suggest replenishment. Expiration tracking by individual purchase batch, automatically updating visual expiration LifeBars, and replacement-cycle LifeBars for recurring household consumables are mandatory first-release features. They support shopping assistance and may not be deferred as optional enhancements.

## Included

- Global natural-language voice interaction through native operations, without a separate chat box. Voice inventory/list entry, lookup and correction; editable text fallback.
- Fast listing of household items by storage location.
- Smart shopping lists: add, remove, correct, check off and confirm purchases.
- Lightweight household inventory with optional quantities, optional dates, qualitative stock states and explicit observation timestamps.
- Inventory-based replenishment suggestions/rules with duplicate prevention.
- Expiration by individual purchase batch; expiration date entry through voice, photos and manual input; automatically updating visual expiration LifeBars.
- Replacement-cycle LifeBars for recurring household consumables.
- Camera, photo-library, handwriting, text and other-app data import. Photo/receipt recognition with editable product/date evidence; long receipts can combine multiple images.
- Basic deduplication/merge across voice, receipt and manual purchase records. Ambiguous duplicates offer a simple one-tap merge; no complex automatic matching system.
- Purchase-history and recorded-price lookup; historical price comparisons only for exactly matching products/specifications. Monthly/yearly totals and details use actual recorded purchases once, never inferred household spending.
- Optional expiration, use-period and check reminders. No forced inventory maintenance or tracking.
- Simple optional suggestions from recorded household memory and purchase history; accept, reject or ignore.
- Free basic shopping-list sharing and family collaboration through web links, with explicit read/edit permissions and revocation; recipients can collaborate in a web browser.
- Editable shared web pages plus shopping-list sharing, downloading and printing in image, PDF, CSV and plain text formats.
- Free trial recognition uses and Pro subscriptions with a meaningful functional difference: Pro has a higher verified AI recognition allowance; basic list sharing and collaboration remain Free. Enforce the difference deterministically.

## Excluded

Recipes, meal planning, dietary advice, nutrition analysis, calorie tracking, cooking assistance, budgeting, e-commerce and social networking are outside the product. Recorded purchase prices, strict same-specification historical comparisons and actual recorded purchase totals are included by the 2026-12-12 assignment. They do not authorize budgeting, predicted spending, invented savings or e-commerce price optimization. Sharing a list is not a social feed. Purchase confirmation records an offline household event; it does not place an order.

No warehouse workflows, supplier catalogs, stock valuation, mandatory counting, lot numbering UI or enterprise inventory management. Do not revive daily usage logging or quantitative lifecycle engines as a requirement for shopping.

## Product rules

1. A name is sufficient to save an inventory item or list entry. Unknown quantity is not zero; no expiration date is valid.
2. Product identity can have aliases; similarly named items are not automatically the same product or purchase batch.
3. “Low”, “enough” and “out” are user observations. Time elapsed, receipt recognition and an overdue LifeBar do not establish current stock.
4. Distinguish confirmed, estimated, unknown and outdated information. Show last confirmation time and freshness separately. Stale observations remain historical, never confirmed current stock.
5. Preserve original date labels, images, sources, stable UUIDs and operation history. Purchase dates are not expiry dates.
6. AI proposes structured intent; deterministic local logic resolves references, checks permissions/entitlements, validates, executes atomically and provides durable Undo.
7. Manual lists and inventory remain local-first and useful offline. Optional synchronization must never be a prerequisite for reading local data.
8. A shopping checkmark or future plan alone must not silently create inventory. An unambiguous completed-purchase statement or receipt can be recorded without a confirmation dialog. Historical purchases do not prove present stock; inventory tracking is optional. Preserve distinct purchase batches and links where inventory is explicitly tracked. This is the approved target behavior, not a claim that the current PURCHASE reducer already separates history and inventory.
9. All AI-generated results are editable, removable and undoable. Automatically execute ordinary unambiguous low-risk operations; require confirmation only for consequential ambiguity or unsafe/destructive actions. Corrections must be simple.
10. List-only use is valid. Never require users to maintain inventory, confirm every receipt/purchase or track every product. Retain optional detailed inventory management.
11. Never invent specifications, prices, current stock or spending. Deduplicate actual recorded purchases before totals; history is not current stock and a plan is not a purchase. Preserve offline reading/basic editing without the network.
12. Family collaboration and static export are separate capabilities. Revocation applies to shared access, but cannot recall downloaded copies.

## Free/Pro policy boundary

The current Worker source uses Free 5 vision/10 NL requests and Pro 100 vision/300 NL requests per verified device per UTC month. These are inherited implementation values, not an approved future pricing policy. The capability floor is now explicit: Free includes basic shopping lists, basic web-link sharing/collaboration, expiration tracking and both visual LifeBar types; Pro provides a higher verified AI recognition allowance. Basic collaboration may not be gated behind Pro. Final numeric AI quotas/pricing and any additional Pro features remain product decisions; encode them in a versioned capability table before implementation and test an observable Free/Pro difference. Preserve local data, export/access and Undo on downgrade; gate new restricted operations rather than hiding household records. Do not invent prices or treat an unlimited development entitlement as production enforcement.

## Historical Phase 0 boundary

The original Phase 0 assignment created only audit documents. No UI redesign, behavior changes, new persisted entities, service integration, branch merges or Phase 1 implementation. Phase 0B established a fresh verified clone and development branch; see [reconciliation](PHASE_00B_RECONCILIATION.md). Previously unpushed work on another machine remains outside the evidence boundary. The original documents did not authorize Phase 0C or Phase 1. The later owner assignment is recorded in CURRENT_TASK.md; see [bounded MVP delivery plan](../voice/mvp/MVP_DELIVERY_PLAN.md). Existing unverified runtime/migration gates still apply.
