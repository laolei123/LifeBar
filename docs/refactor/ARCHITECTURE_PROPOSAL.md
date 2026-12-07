# Proposed household shopping architecture

Status: design only. No entities, behavior or integrations are created in Phase 0. Phase 0B verified remote MVP 90fb468e as the unchanged source baseline and created a fresh development checkout; see [reconciliation](PHASE_00B_RECONCILIATION.md). Mac gates and any unavailable unpushed work remain unresolved.

## Domain boundaries

Use a small local domain with identity, household observations, shopping and lifecycle as separate concerns. Existing TrackedItem remains the compatibility anchor for a physical purchase batch or replacement cycle. Do not rename it or reinterpret a historical UUID as a canonical product. A future schema can add identity/list links without replacing its dates, image references or logs.

| Concept (future, not current schema) | Minimum responsibility | Explicit limits |
| --- | --- | --- |
| Product identity | Stable local product UUID, display name, user-confirmed aliases, optional brand/size/barcode | No universal commerce catalog; names alone do not prove identity |
| Inventory observation | Product/batch reference, optional amount+unit, qualitative state, confirmedAt, source, revision | Historical observation, not perpetual current stock |
| Purchase batch | Existing TrackedItem UUID, optional product link/purchase date, lifecycle record, optional remaining quantity | Different purchases/expiries stay distinct |
| Shopping list | Stable UUID, title, local ownership or optional household scope, revision | Simple household list, no orders/payments |
| Shopping-list item | Stable UUID, optional product link, editable text, optional requested amount/unit, pending/checked/purchased state | Desired amount is separate from inventory amount |
| Replenishment rule | Product/list link, enabled flag, low/out trigger or optional quantity threshold | No demand forecasting or warehouse planning |
| Purchase confirmation | Local operation/request ID, confirmed list item IDs, batch IDs, observed purchase time | Receipt and voice are evidence for the same possible event, not automatic double purchase |
| Operation receipt/history | Versioned changes across affected entities, revisions, actor/scope, idempotency key | Durable local transaction history, not raw AI output as authority |
| Household membership | Owner/editor/viewer grants scoped to shared lists | Optional later sync boundary; personal inventory stays private unless explicitly shared |

Aliases belong to the household/user vocabulary. Normalize case, whitespace and diacritics for candidates; preserve entered text. “Milk” can refer to several brands/sizes/batches. Resolve exact IDs first, then confirmed aliases, then present ambiguous candidates. AI may suggest an alias but cannot silently merge identities. Barcode equality can propose a match; it does not establish that two scans represent one purchase.

## Inventory truth and optional amounts

Represent quantity as optional finite nonnegative amount with an explicit unit and observation time. Keep requested shopping quantity separate. Unknown is nil, not 0 or 1. Do not convert incompatible units or infer partial consumption from time. A user can record “running low” without a measurement.

Qualitative states: unknown, enough, low, out. Store the reported state and its confirmation time/source. Derive freshness separately as unknown/recent/stale using an explicit product-level policy and injected clock. This is confidence about an observation, not proof of stock. Render “Enough — confirmed Monday” or “Last confirmed enough, needs checking”; never present stale information as confirmed current stock. No default “recent” window is approved yet; test the chosen policy before shipping. A lastSeenAt proves presence only at that time, not quantity/enough status. A receipt establishes a proposed purchase at a past time, not today's stock.

A historical batch marked active with no observation remains unconfirmed. Expiration does not imply depletion. “Used up” may establish out for the selected batch; only establish product-level out when other batches are explicitly accounted for. Corrections arriving from stale clients must not overwrite newer observations without reconciliation.

## Batch expiration and lifecycle preservation

Expiration tracking and both expiration/replacement-cycle visual LifeBars are mandatory first-release capabilities. All three date-entry paths (voice, photo-assisted review and manual input) must reach the same evidence-aware validation and transaction boundary. Visual time progress must update as the clock advances and after foreground/relaunch/date edits without implying stock depletion; no user edit is required merely to refresh a LifeBar. Missing dates show unknown rather than fabricated progress.

Reuse LifecycleRecord Evidence, Sourced, CivilDate, LifecycleDate, validation and the pure time engine. Retain every original label with its source text/precision/timezone and stable date ID. Purchase dates, best-before/use-by dates, estimates and replacement reminders have distinct meaning. Opening/storage events append facts; they never rewrite a printed label or extend it automatically.

One product can have several purchase batches with different optional expiration dates. A list row represents a desired product, not one expiry. Purchase confirmation creates a new batch even when a prior batch exists unless the user explicitly identifies the same purchase. Unknown dates remain absent; no tracking end is required for a recognized item. Keep expiry/cycle progress strictly time-based and separate from stock. Legacy consumption/usage values remain readable but do not become current quantities or drive a percentage automatically.

## Deterministic command pipeline

```text
Speech / typed text / camera / receipt
  -> recoverable local draft with local request ID
  -> provider-specific structured proposal (untrusted)
  -> DTO version validation and evidence normalization
  -> local identity resolution + ambiguity review
  -> local permission + entitlement + revision + domain validation
  -> one accepted command batch
  -> serialized local transaction: domain changes + history + durable receipt
  -> projections: shopping list / inventory / LifeBar / reminders / widget
```

Extend, rather than bypass, Shared/Input and ItemOperations. A future protocol should define list add/remove/change, stock observation, purchase confirmation, lifecycle update/query and suggestion acceptance as separate intents. Existing MVP replenish/reset must not be reused as list replenishment. Envelopes carry schema version, local request correlation, input method, intents, target candidates and clarification. Reject unknown actions/keys, invalid IDs, impossible dates, nonfinite amounts, oversized output and attempts to assert verified evidence/permissions/Pro. Provider adapters never receive ModelContext or subscription authority.

AI interprets utterances; deterministic logic chooses legal commands. Broad/destructive/ambiguous requests require explicit local review. A plan with one invalid operation applies nothing. Manual fallback remains available during offline/quota/auth failures. Do not automatically retry paid requests after uncertain completion.

## Purchase confirmation, duplicate prevention and atomicity

Checking a shopping row marks shopping progress only. An explicit “bought these” review chooses selected rows, optional amounts, optional purchase/expiry evidence and creates batch links. In one transaction mark purchases, create batches, persist the confirmation ID, and record before/after snapshots. On replay of the same local ID return the previous receipt; Undo does not delete that receipt or implicitly permit redo.

Deterministic IDs prevent retry duplicates. A normalized product/date/receipt fingerprint only flags likely duplicates across independently captured voice/receipt inputs; it cannot safely suppress legitimate repeated purchases. Keep original image/evidence; ask whether it is the same purchase when uncertain. Do not deduplicate solely by product name or OCR text. Distinct receipt lines may be distinct batches.

Replenishment triggers use explicitly confirmed low/out or an opt-in threshold evaluated against a sufficiently fresh comparable measurement. Stale/unknown stock yields “check stock”, not automatic confirmed out. Default to suggestions requiring acceptance. Key pending suggestions by rule+product+list+trigger revision and link to pending list rows so repeated evaluations do not add duplicates. Existing unrelated manual list entries are not silently overwritten. Any future auto-add option must be explicit, idempotent and undoable.

## Durable Undo and local concurrency

Keep one main-app writer and dedicated non-autosaving contexts. Generalize OperationBatch to a versioned multi-entity change envelope while retaining v1 item snapshot and v2 item-batch decoders. Validate expected revisions, create all entity/history/receipt mutations, then save once; rollback all on error. Draft cleanup failure after save returns success with cleanup pending. Tests must cover crash/relaunch on both sides of commit.

Undo compares expected after-state for every affected record. Conflicts reject the whole reversal rather than erasing later edits. Append/retain reversal history and receipts. Do not erase evidence assets still referenced by old logs. Read-only queries do not consume Undo. A future synced Undo is a new authorized compensating operation subject to remote revisions and current permissions, not a rewind of other family members' work.

## Local-first storage and optional sync

Keep LifeBar App Group/store identity and local manual operation path. Current CloudKit setting is .none. Do not enable automatic CloudKit on the current schema as a shortcut: unique attributes, opaque JSON, record history, assets and sharing semantics require a separate feasibility test.

Define a storage-facing command boundary first. Later use an opt-in sync adapter with durable outbox/inbox, global operation IDs, per-record versions, tombstones, retries and explicit conflict handling. Local commit includes its outbox entry; network failure never rolls back an accepted local change. Do not sync raw audio, images, transcripts or personal inventory by default. Minimize projections sent to the AI.

Free basic family collaboration through web links initially scopes to shopping lists. Provide browser-based list viewing/editing according to owner-granted permissions, not only an iOS deep link or a downloaded static copy. Treat read/edit link credentials as scoped capabilities: validate them server-side, support revocation/expiry, avoid exposing them in logs/analytics, and prevent access to unrelated lists/private inventory. The exact browser hosting and synchronization provider is deferred to an approved implementation task; no service is integrated here. Owner manages membership, editors change rows, viewers read/export. Authorization is enforced by the synchronization authority as well as local checks. Accepting an invite must not publish private inventory. Revoked clients retain downloaded data but lose server read/write access; offline pending edits rejected after revocation remain recoverable private drafts. Field-level merges may handle independent list edits; conflicting purchases/identity/stock updates require explicit resolution, never last-write-wins deletion of evidence. Choose the sync provider only after validating these semantics; no new external service is integrated now.

## Free and Pro enforcement

Introduce a domain capability policy independent of theme code. Local deterministic guards gate new restricted operations; the server enforces verified AI quotas and shared-resource authorization. StoreKit credentials must be verified, not merely decoded. Model expiry, revocation, grace/offline cache and restore; retain last-known verification time. Unknown entitlement defaults to Free capabilities without deleting local data. Downgrades preserve viewing, correction, export and Undo.

Reuse Worker reservation design, not its device identity as a family account. Define whether quotas belong to device, purchaser or household before cloud rollout. Local display headers are advisory; cached client Pro flags never authorize server usage. Quota exhaustion preserves drafts; local tasks do not require cloud inference. The required capability floor is Free basic list sharing/web collaboration plus expiration and both LifeBars; Pro must offer a higher verified AI allowance. Final numeric limits/pricing remain a product decision. Do not paywall basic collaboration or reinterpret the development entitlement as production licensing.

## Dependencies and open decisions

Before schema work: verify actual local head, capture branch-store fixtures, run Mac compilation/migration tests, decide freshness wording/window and capability policy. Before family sync: settle identity, invitations, owner transfer, revocation, conflict protocol and provider feasibility. These are release gates, not reasons to add enterprise structures. No UI redesign is proposed here; future flows should use existing presentation boundaries.
