# Phase 00 repository audit

Audit date: 2026-12-07 UTC. Repository found through the connected GitHub account: [laolei123/LifeBar](https://github.com/laolei123/LifeBar). **Remote snapshot audit; original local checkout unavailable.**

## Actual workspace and evidence boundary

The supplied cwd is `/workspace`. Its `.git` directory is empty/read-only and `git status --short --branch` fails: “not a git repository”. Searches of workspace and bounded /tmp and /home locations found no Swift checkout, Xcode project or AGENTS.md. Initial workspace directories library-files, scratch and shared/downloads contained no supplied source files. No original local branch, HEAD, status, staged edits, untracked files, local-only refs or reflogs can be established. This is not a clean-working-tree finding.

A connected-provider search found the repository above, with main as default branch. Both shell clone attempts failed (configured proxy connection failed; without proxy, github.com DNS resolution failed). No repository was initialized to substitute invented history. GitHub connector reads supplied all nine branch lists, complete recursive trees (none truncated), histories (each under one 100-entry page) and all 221 distinct text blobs. 528 branch file copies were reconstructed in `/tmp/lifebar-audit/<branch-with-slashes-replaced-by-__>`; Git blob SHA-1 checks match all 528 copies after removing patch-transport trailing newlines. These are source snapshots, not Git worktrees. Binary assets are absent from the published trees, not silently omitted by the download.

Documentation deliverables are in `/workspace/docs/refactor`, ready to copy into the eventual authoritative checkout. No source behavior, remote ref, feature branch or existing user file was changed. No commit can safely be made against an absent checkout. Remote data must not be assumed to include the user's latest local work.

## Remote branches inspected

| Branch | Exact head | Tracked blobs |
| --- | --- | ---: |
| `feat/fun-share-cards` | `361f4b114a44e329621b3264ec2f7ce7ed8025b9` | 90 |
| `feat/phase2-ui` | `601fa2975c2df0e59194fef8d42181a6dc1c825b` | 34 |
| `feat/phase3a-worker` | `41f1ee0b55c7b087aa3d12b5ed97b9afd194eca6` | 45 |
| `feat/phase3b-ios-ai` | `de70eefbabffd06df026fae96dc7731ebe1aadc2` | 76 |
| `feat/phase4-widgets-notifications` | `7aae224a6a1579d9578d94621aebda8703a8c126` | 106 |
| `fix/gemini-3-5-flash-lite` | `51488a7c4f0539f0404c284871ac0d74eb7a6236` | 46 |
| `main` | `3f2357f16103a0afd69968089e94a0caae54214c` | 23 |
| `refactor/mvp-simplification` | `90fb468e1ae5e39c4345c5c35ad1619c32a577a0` | 60 |
| `refactor/phase1-5-universal` | `4d7c2edc20aa41504cbd4b6003d4f3431c6253d5` | 48 |

## History relationships

```text
3f2357f main (root)
  ├─ 4d7c2ed universal ─ 90fb468 MVP
  ├─ 601fa297 phase2 ─┐
  └─ 41f1ee0 worker ──┴─ 6dff8e0 merge ─ de70eef iOS AI ─ 361f4b1 share ─┐
          └─ 51488a7 Gemini fix ──────────────────────────────────────────┴─ 55a8ecd merge ─ 7aae224 phase4
```

API parent links establish these relationships; no local merge-base computation was possible. MVP and phase4 diverge at main; phase4 does not include universal/MVP. Main has only the original root commit. Remote histories are not evidence about unpushed branches.

## Baseline decision

Recommend **refactor/mvp-simplification at 90fb468e**, provisionally, after original local-state reconciliation and Mac validation. It is a direct child of universal and preserves the four-model persistence boundary, v2 evidence, batch transaction/Undo and image/history compatibility while simplifying active lifecycle behavior. The preferred branch is supported by contents, not its name. Universal has useful optional measurement semantics but exposes broader engines. Phase4 has more integrations but older quantity/date math and operation contracts; choosing it would discard newer evidence and transaction work. Main is too small to be a safe implementation shortcut.

“Stable/reusable” here describes architecture and source safeguards, not proven runtime reliability. Existing docs explicitly disclaim iOS execution. No feature qualifies as implemented and runtime-verified from evidence available in this audit.

## Feature status inventory

References are branch-qualified and relative to repository root. Symbols are code references; line numbers vary by branch.

| Feature | Status | Source evidence / boundary |
| --- | --- | --- |
| Manual item management | Implemented in source but not runtime-verified | MVP: LifeBar/App/RootView.swift, ManualItemEditor.swift; Shared/Services/ManualItemDraft.swift and MVPItemService.swift add/update/complete/reset |
| Expiry/Cycle LifeBar | Implemented in source but not runtime-verified | MVP: Shared/Lifecycle/LifecycleEngine.swift evaluate; Shared/Lifecycle/LifecycleRecord.swift primaryType; LifeBar/Components/TimeLifeBar.swift |
| Evidence/date-only/unknown states | Implemented in source but not runtime-verified | MVP: LifecycleRecord.swift Evidence, CivilDate, LifecycleDate; LifecycleValidation.swift; date-only timezone/DST tests |
| Quantitative consumption/usage engines | Deprecated but retained for compatibility | MVP: Shared/Compatibility/LegacyQuantityEngine.swift, ConsumptionLearning.swift; legacy raw types and low-level commands remain; active MVP validator rejects quantity inputs |
| Inventory freshness | Partially implemented | MVP LifecycleRecord.lastSeenAt and ItemOperations .seen record presence; no complete qualitative stock/freshness policy or product-level inventory |
| Native Speech | Implemented in source but not runtime-verified | MVP LifeBar/Features/Voice/SpeechController.swift; on-device Speech/audio cleanup; QuickCommandSheet.swift uses transcript |
| General natural-language assistant | Partially implemented | MVP Shared/Input/LocalCommandParser.swift is bounded English grammar. StructuredInput.swift InputCoordinator and provider protocols are seams; no live cloud adapter in MVP |
| Atomic operations / durable Undo | Implemented in source but not runtime-verified | MVP Shared/Services/ItemOperations.swift executeBatch:119, undo:413, hasApplied:108; Shared/Models/OperationLog.swift OperationBatch/ItemSnapshot; InputApplicationService.apply |
| Recoverable input drafts | Implemented in source but not runtime-verified | MVP Shared/Input/InputDraftStore.swift; InputApplicationService.swift saves before provider use, receipt guards replay |
| Cloud AI HTTP client | Implemented in source but not runtime-verified | iOS AI/phase4 LifeBar/Services/API/LifeBarAPIClient.swift actor with HTTPS, no redirects, signed exact bytes; WorkerDTO.swift older six-operation schema |
| Worker parsing/failover/schema validation | Implemented in source but not runtime-verified | Worker branch worker/src/index.ts createApp, providers.ts generateValidated, schemas.ts groundItem/confirmOperations. Historical mocked test claims are not current execution or deployed proof |
| Native camera / Photos import | Implemented in source but not runtime-verified | iOS AI/phase4 LifeBar/Features/Capture/CameraController.swift CameraHardware/CameraController; CaptureScreen.swift PhotosPicker |
| Apple Vision OCR / compression | Implemented in source but not runtime-verified | iOS AI/phase4 Capture/ImageProcessor.swift process uses ImageIO + VNRecognizeTextRequest; LocalOCRFallback.items is heuristic |
| Receipt/photo recognition workflow | Partially implemented | CaptureSessionModel.swift queues drafts/OCR/Worker; ReviewRowEditor.swift preserves provenance. No live provider/verifier/hardware evidence; absent from MVP |
| Structured input trust validation | Implemented in source but not runtime-verified | MVP StructuredInput.swift InputValidator.commands/decodeCloudResponse; Worker schemas.ts strict Zod + cross-field constraints; contracts are different and need translation |
| App Attest client | Implemented in source but not runtime-verified | iOS AI/phase4 API/AppAttestAuthorizer.swift; Local/SecureStore.swift. Requires provisioned hardware and external verifier |
| Apple verifier/enrollment service | Missing | worker/src/verification.ts RemoteAppleVerifier is HTTP client, not Apple chain/assertion/JWS verification implementation; PHASE3B.md describes required external endpoints |
| Deployment configuration | Configuration placeholder | worker/wrangler.toml empty APPLE_VERIFIER_URL and REPLACE_WITH_QUOTA_KV_NAMESPACE_ID; .dev.vars.example is not deployed configuration |
| Quota engine | Implemented in source but not runtime-verified | worker/src/quota.ts QuotaCoordinator/DurableQuotaService; types.ts LIMITS. Atomic per-device reservation, KV checkpoint; no current tests ran |
| Free/Pro subscriptions | Partially implemented | Tier-aware Worker limits and QuotaStore exist; iOS AppAttestAuthorizer.swift NoSubscriptionCredential returns nil; no StoreKit purchase/restore/production entitlement service |
| MVP entitlement interface | Configuration placeholder | Shared/Theme/ThemeConfiguration.swift UsageEntitlement, UnrestrictedDevelopmentEntitlement; protocol is not enforced product licensing |
| Reminder planning | Implemented in source but not runtime-verified | MVP Shared/Reminders/ReminderPolicy.swift plan: calendar, quiet hours, dedup/snooze inputs; delivery explicitly excluded |
| Delivered notifications | Implemented in source but not runtime-verified | phase4 LifeBar/Services/Notifications/NotificationManager.swift SystemDigestScheduler, delegate and DigestPlan.swift; absent from MVP |
| Widget extension / action queue | Implemented in source but not runtime-verified | phase4 LifeBarWidget/*.swift, Shared/WidgetBridge/WidgetSnapshotStore.swift, LifeBar/Services/Local/WidgetProjection.swift; main app owns writes |
| Themes | Partially implemented | MVP Shared/Theme/ThemeConfiguration.swift minimal/pixel/bloom/paws tokens + TimeLifeBar; older LifeBar/Theme/ThemeManager.swift only minimalist/pixel. Visual/accessibility acceptance pending |
| Share cards | Implemented in source but not runtime-verified | share/phase4 LifeBar/Features/Sharing/*.swift, Shared/Models/ShareCardPayload.swift; not shopping-list export |
| Share artwork | Configuration placeholder | LifeBar/Assets.xcassets/share_*.imageset/Contents.json slots have no committed image binaries; fallback rendering exists; scripts/check_share_assets.py checks manifests only |
| Persistence/content migration | Implemented in source but not runtime-verified | MVP Shared/Persistence/SharedModelContainer.swift schema/makePersistent; Phase15Migration.swift migrate; ItemAssets.swift; disk tests written only |
| Optional cloud synchronization | Missing | SharedModelContainer explicitly sets cloudKitDatabase .none; App Group is local IPC, not cloud sharing |
| Product identity/aliases | Partially implemented | LifecycleRecord.ProductDetails productIdentifier/barcode/brand are fields on individual records; no canonical identity or alias resolver |
| Optional shopping stock model | Missing | Legacy quantities are not a current-stock contract; no full qualitative states/last-confirmed policy |
| Shopping lists/items | Missing | No list persistence/services; InputMethod.list is only an input discriminator |
| Replenishment rules | Missing | MVP .replenish maps to .reset (StructuredInput.swift), not “add to shopping list” |
| Purchase confirmation / list duplicate prevention | Missing | Request receipts guard replay of commands, not receipt-vs-voice purchases or list-to-batch linking |
| Family collaboration/permissions | Missing | No membership/ACL/sync implementation; App Group entitlements are not family sharing |
| List share/download/print | Missing | UI share cards do not implement list snapshots, text/PDF output or printing |

## Debt and architectural conflicts

- MVP forbids new quantities at the facade/validator while the new direction explicitly permits optional amounts. Adapt policy deliberately; do not turn retired quantitative estimators back on.
- MVP .replenish means lifecycle reset. Future shopping replenishment must use a separate intent and operation.
- Phase3B OperationPlanner applies operations separately; MVP applies all accepted commands once. Copying the old planner breaks whole-request atomicity.
- Phase2+ persisted quantity/storageLocationRaw/dateBasisRaw, Phase3B sourceMetadata and OperationLog.resolution differ from universal/MVP. The existing migration fixture covers main, not those branch-specific stores.
- Old snapshot decoding/defaults and new decoding can ignore unknown fields. Silent loss of branch-specific metadata during re-encoding is a migration risk even if JSON decodes.
- Older Freeze/thaw math and required tracking ends conflict with evidence-preserving unknown dates; keep MVP lifecycle truth.
- Duplicate top-level ThemeManager and DigestPlan definitions would collide when importing older files. Widget DTOs depend on the old time/quantity clock and two-theme codes.
- Pure SwiftData schema inference is not a proven migration plan. Full-inventory fetches, pending-row materialization, unlimited history/image retention and main-actor work require profiling.
- No cloud sharing, durable distributed conflict policy or household-level identity/entitlement model exists. Per-device quota is not a household subscription.
- Permission strings, mocks, artwork manifests, protocols and old verification prose are not runtime evidence.

See BRANCH_REUSE_MATRIX.md, DATA_MIGRATION_PLAN.md and VERIFICATION_BASELINE.md. Next task: reconcile authoritative local state, then establish a Mac build/test and real-store migration baseline before feature work. Phase 1 has not started.
