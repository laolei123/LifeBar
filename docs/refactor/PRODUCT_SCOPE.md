# LifeBar product scope — Phase 0

Status: future product direction, clarified by Phase 0B on 2026-12-07. No implementation authorization is implied. This scope supersedes the time-only product scope in the audited MVP README for future work; it does not change current behavior.

LifeBar is a voice-first AI Household Shopping Assistant. Its primary job is to turn household language into useful shopping lists and maintain just enough inventory knowledge to suggest replenishment. Expiration tracking by individual purchase batch, automatically updating visual expiration LifeBars, and replacement-cycle LifeBars for recurring household consumables are mandatory first-release features. They support shopping assistance and may not be deferred as optional enhancements.

## Included

- Natural-language voice interaction with editable text fallback and review.
- Smart shopping lists: add, remove, correct, check off and confirm purchases.
- Lightweight household inventory with optional quantities, optional dates, qualitative stock states and explicit observation timestamps.
- Inventory-based replenishment suggestions/rules with duplicate prevention.
- Expiration by individual purchase batch; expiration date entry through voice, photos and manual input; automatically updating visual expiration LifeBars.
- Replacement-cycle LifeBars for recurring household consumables.
- Photo and receipt recognition with review of product identity and date evidence.
- Free basic shopping-list sharing and family collaboration through web links, with explicit read/edit permissions and revocation; recipients can collaborate in a web browser.
- Shopping-list sharing, downloading and printing.
- Free and Pro tiers with a meaningful functional difference: Pro has a higher verified AI recognition allowance; basic list sharing and collaboration remain Free. Enforce the difference deterministically.

## Excluded

Recipes, meal planning, dietary advice, nutrition analysis, calorie tracking, cooking assistance, budgeting, e-commerce and social networking are outside the product. Receipt prices may remain as legacy evidence, but do not become budgets, savings claims or price optimization. Sharing a list is not a social feed. Purchase confirmation records an offline household event; it does not place an order.

No warehouse workflows, supplier catalogs, stock valuation, mandatory counting, lot numbering UI or enterprise inventory management. Do not revive daily usage logging or quantitative lifecycle engines as a requirement for shopping.

## Product rules

1. A name is sufficient to save an inventory item or list entry. Unknown quantity is not zero; no expiration date is valid.
2. Product identity can have aliases; similarly named items are not automatically the same product or purchase batch.
3. “Low”, “enough” and “out” are user observations. Time elapsed, receipt recognition and an overdue LifeBar do not establish current stock.
4. Distinguish confirmed, estimated, unknown and outdated information. Show last confirmation time and freshness separately. Stale observations remain historical, never confirmed current stock.
5. Preserve original date labels, images, sources, stable UUIDs and operation history. Purchase dates are not expiry dates.
6. AI proposes structured intent; deterministic local logic resolves references, checks permissions/entitlements, validates, executes atomically and provides durable Undo.
7. Manual lists and inventory remain local-first and useful offline. Optional synchronization must never be a prerequisite for reading local data.
8. A shopping checkmark alone must not silently create inventory. Explicit purchase confirmation creates a distinct batch and links the event to its list entry.
9. Family collaboration and static export are separate capabilities. Revocation applies to shared access, but cannot recall downloaded copies.

## Free/Pro policy boundary

The current Worker source uses Free 5 vision/10 NL requests and Pro 100 vision/300 NL requests per verified device per UTC month. These are inherited implementation values, not an approved future pricing policy. The capability floor is now explicit: Free includes basic shopping lists, basic web-link sharing/collaboration, expiration tracking and both visual LifeBar types; Pro provides a higher verified AI recognition allowance. Basic collaboration may not be gated behind Pro. Final numeric AI quotas/pricing and any additional Pro features remain product decisions; encode them in a versioned capability table before implementation and test an observable Free/Pro difference. Preserve local data, export/access and Undo on downgrade; gate new restricted operations rather than hiding household records. Do not invent prices or treat an unlimited development entitlement as production enforcement.

## Phase 0 boundary

Only audit documents are created. No UI redesign, behavior changes, new persisted entities, service integration, branch merges or Phase 1 implementation. Phase 0B established a fresh verified clone and development branch; see [reconciliation](PHASE_00B_RECONCILIATION.md). Previously unpushed work on another machine remains outside the evidence boundary. No Phase 0C or Phase 1 work is authorized by these documents.
