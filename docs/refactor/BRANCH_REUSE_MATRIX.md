# Branch reuse matrix

Remote heads are pinned in PHASE_00_REPOSITORY_AUDIT.md. Original local branches are unavailable. Reuse means extract/adapt selected modules on a future isolated branch after approval, not merge feature branches. Nothing has been merged or copied into application source.

## Branch-by-branch decision

| Branch | Reuse assessment | Compatibility risk / decision |
| --- | --- | --- |
| main 3f2357f1 | Original model, item operations, core/date tests and Phase 1 fixtures | Historical compatibility reference, not sufficient feature baseline |
| refactor/phase1-5-universal 4d7c2edc | Evidence/date model, pure lifecycle, image deduplication, typed history, atomic batch Undo, migration/input/reminder seams | Four active engines exceed new scope. MVP already inherits its useful safeguards; retain old tests as compatibility coverage |
| refactor/mvp-simplification 90fb468e | Recommended provisional foundation. Active time engine, manual facade, local parser, native Speech, four themes, durable request receipts | Existing quantity prohibition and reset semantics need deliberate future adaptation; no cloud/capture/list implementation; no runtime proof |
| feat/phase2-ui 601fa297 | Interaction patterns, InventoryLogic and Phase2Tests for historic behavior | Older two-theme UI, quantity/location/dateBasis columns and freeze math; avoid replacing MVP RootView/models/services |
| feat/phase3a-worker 41f1ee0b | Independent worker/src HTTP/input validation, providers, quotas, trusted verifier seam and tests | Original provider defaults; missing actual verifier and deployment config. Worker six-intent contract is inventory-only |
| feat/phase3b-ios-ai de70eefb | Camera, Vision OCR, speech lifecycle, HTTP/auth clients, protected drafts and correction memory | Older DTOs, mandatory quantity, separate-per-intent commits, branch-specific snapshots and required date review assumptions |
| feat/fun-share-cards 361f4b11 | Share sheet/image rendering patterns, ShareCardTests | No shopping-list export/printing; art slots lack binaries; monthly/savings-oriented payload must not expand product scope |
| fix/gemini-3-5-flash-lite 51488a7c | worker/src/providers.ts structured JSON schema request adaptation; worker/test/gemini.test.ts; wrangler defaults | Configured model name is not availability/interoperability proof. Retain overrides and mock tests; require staging verification later |
| feat/phase4-widgets-notifications 7aae224a | Latest combined older integration snapshot, includes Gemini fix, WidgetBridge and notification delivery | Does not include universal/MVP. Widget projection/clock/theme/date assumptions and duplicate type names require adapters |

## Component-level extraction plan

References below use MVP or phase4 unless indicated; paths are exact relative repository paths. Phase4 carries iOS AI and share implementations. All iOS components are source-only verified; see verification baseline.

| Component | Specific files / symbols | Dependencies | Required adaptation / tests |
| --- | --- | --- | --- |
| Speech | MVP LifeBar/Features/Voice/SpeechController.swift; QuickCommandSheet.swift | Speech, AVFoundation, privacy strings, on-device language model | Prefer already-integrated MVP version (different blob from iOS AI). Test permission denial, interruptions, cancellation, offline/text fallback on physical device |
| Local interpretation | Shared/Input/LocalCommandParser.swift | ItemSnapshot, bounded English grammar | Keep fallback; add shopping intents only through new contract tests, not regex expansion presented as arbitrary language |
| AI client | LifeBar/Services/API/LifeBarAPIClient.swift actor, WorkerDTO.swift | URLSession, request authorizer, QuotaStore | Keep HTTPS/no redirects/exact-byte signing; version DTOs and translate to new proposals. Test correlation, malformed/unknown fields, quotas, cancellation |
| Cloudflare Worker | worker/src/index.ts createApp; http.ts, input.ts, providers.ts, prompts.ts, types.ts | Cloudflare bindings, Zod, provider credentials | Use Gemini-fix/phase4 provider version. Redesign shopping intents explicitly; preserve bounds/fail-closed behavior. Do not deploy in audit |
| Structured validation | worker/src/schemas.ts groundItem/confirmOperations; MVP Shared/Input/StructuredInput.swift InputValidator | Zod vs Codable, evidence/source vocabularies | Two incompatible schemas require translation; server output remains untrusted. Keep local target/revision checks and unknown-date semantics |
| Camera | LifeBar/Features/Capture/CameraController.swift CameraHardware/CameraController/CameraPreview | AVFoundation, UIKit/SwiftUI, serial queue | Extract hardware layer; preserve activation-generation guards. Test rapid shots/background/permission denial and actor isolation with SDK |
| OCR/images | Features/Capture/ImageProcessor.swift process + LocalOCRFallback | Vision, ImageIO, UIKit | Reuse compression/orientation/metadata stripping; OCR output is evidence, not verified truth. Test rotation, oversized input, ambiguous dates and no invented expiry |
| Receipt/photo workflow | CaptureSessionModel.swift, CaptureScreen.swift, ReviewRowEditor.swift | Old DTO/draft/correction/planner/model types, PhotosPicker | Rewrite commit adapter for one batch, optional quantity/dates and product vs purchase identity. Receipt purchase date never becomes expiry |
| Request authentication | Services/API/AppAttestAuthorizer.swift; Services/Local/SecureStore.swift; worker/src/verification.ts | DeviceCheck, CryptoKit, Keychain, external enrollment/challenge/verifier | Client and HTTP verifier hook are reusable; actual trusted Apple verification service is missing. Test raw body/path binding, replay counters and revoked entitlement with real hardware later |
| Quota enforcement | worker/src/quota.ts QuotaCoordinator/DurableQuotaService; types.ts LIMITS; Services/API/QuotaStore.swift | Durable Objects, KV, verified identity/tier | Preserve atomic reservations; decide household vs device scope. Test concurrent reservations/UTC rollover/tier downgrade/unavailable storage |
| Subscription seam | API/AppAttestAuthorizer.swift SubscriptionCredentialProviding/NoSubscriptionCredential; MVP Shared/Theme/ThemeConfiguration.swift EntitlementProviding | Actual StoreKit lifecycle absent | Replace nil/unrestricted implementations in production path; no reuse claim for paywall/restore/verified entitlement implementation |
| Widgets | LifeBarWidget/*.swift; Shared/WidgetBridge/WidgetSnapshot.swift and WidgetSnapshotStore.swift; Local/WidgetProjection.swift | WidgetKit/AppIntents, App Group atomic files, main writer, URL routing | Reuse snapshot/action queue pattern, not old HP/quantity projection. Adapt to optional dates/freshness/four themes; test queue replay, stale versions and process boundaries |
| Notifications | LifeBar/Services/Notifications/NotificationManager.swift, DigestNotificationDelegate.swift; MVP Shared/Reminders/ReminderPolicy.swift | UNUserNotificationCenter, calendar, permissions | Keep MVP planning; adapt delivery backend without importing old DigestPlan of same name. Test dedup/snooze/DST/denial/tap routes on device |
| Themes | MVP Shared/Theme/ThemeConfiguration.swift + LifeBar/Components/TimeLifeBar.swift | Observation, defaults, presentation tokens | Preserve four-theme identity and minimalist->minimal compatibility. Do not import duplicate older ThemeManager. Accessibility/visual finish not proven |
| History/Undo | MVP Shared/Services/ItemOperations.swift executeBatch/undo; Models/OperationLog.swift; Persistence/ItemAssets.swift | Four registered SwiftData models, v2 snapshots, asset references, revisions | Extend multi-entity batches with backward decoders; retain read-only-query behavior/replay receipts and old bytes. Test all-or-none rollback/conflicting Undo/relaunch |
| Draft recovery | MVP Shared/Input/InputDraftStore.swift, InputApplicationService.swift; older Local/DraftStore.swift and CorrectionMemoryStore.swift | Atomic protected local files, local IDs | Choose one ownership/version policy; do not allow old per-row completion to break new whole-plan atomicity. Never learn dates from name corrections |
| Data migration | Shared/Persistence/Phase15Migration.swift, SharedModelContainer.swift; LifeBarTests/PersistenceMigrationTests.swift | App Group, SwiftData inferred additive schema, legacy fixtures | Covers Phase 1 origin only; branch-specific on-disk fixtures are additional gates. Never reset/fallback to private empty store |
| Static list sharing | Sharing/ShareCardSheet.swift presentation pattern only | UIKit sharing/rendered image | New list text/PDF/print implementation needed; old share cards cannot satisfy list export acceptance |

## Evidence of differing implementations

Tree blob comparison shows MVP and universal have identical TrackedItem and OperationLog files, but differing ItemOperations. Phase3B/share/phase4 share a different TrackedItem/OperationLog/ItemOperations set containing sourceMetadata/quantity/resolution. Speech is identical across those three old integration branches but differs from MVP. Worker providers are identical in Gemini fix and phase4; original worker/iOS AI/share retain the older provider blob. These facts support selective reuse, not blanket “latest branch wins”.

No component is approved as production-ready solely because an old branch document reports static checks or mocked tests.
