# Phase 3B — iOS capture, OCR, speech/text and Worker integration

## Branch prerequisite

At implementation time `main` contained Phase 1; Phase 2 and Phase 3A were unmerged. This branch was created from `feat/phase2-ui`, then merged `feat/phase3a-worker` to keep the exact backend contract in-tree. Neither prerequisite branch nor main was modified. The final feature commit contains the iOS work; the branch also contains the prerequisite merge.

## Files and architecture

- `LifeBar/Services/API/WorkerDTO.swift`: Codable/Sendable Worker item, source-date, operation, envelope, health, error and quota types. Operation discriminators and payload shapes are checked when decoding. JSON property spelling matches worker/src/schemas.ts. No snake-case conversion is applied.
- `LifeBarAPIClient.swift`: actor, injectable URLSession and request authorizer. GET health; POST vision (JPEG/base64, locale, timezone, optional localOcrHint); POST NL (text, inventory UUID/name pairs, timezone). Signed bytes are the exact sorted-key JSON bytes uploaded. HTTPS origins only; redirects are rejected. Timeout/offline/HTTP errors are typed. Quota headers are recorded even on 429; provider metadata is recorded on success. No provider API keys ship in the app.
- `QuotaStore.swift`: observable, persistent Worker header state behind a protocol. Unverified 0/0 health/auth responses never erase verified state. Free/Pro hints derive from Worker limits, not a client tier override. Subscription credentials use a separate protocol whose Phase 3B implementation returns nil; no StoreKit paywall/entitlement implementation was added.
- `AppAttestAuthorizer.swift`: real DeviceCheck key generation, enrollment attestation and per-request assertions, challenge/body/path/method/device binding. Key IDs are scoped to the verification-service URL and stored in Keychain. The authorizer is cached so capture/voice share one in-flight enrollment. Unsupported devices/Simulator fail closed and retain local workflows. See the external-service contract below.
- `AISettingsSection.swift`: Worker/verifier origins, Keychain shared secret, health check, quota status and enrollment reset. Changing configuration/resetting is disabled during active processing. Enrollment reset keeps device ID and monthly quota intact.
- `LifeBar/Services/Local/SecureStore.swift`: anonymous UUID, shared secret and attestation key references in Keychain using AfterFirstUnlockThisDeviceOnly.
- `DraftStore.swift`: actor-owned atomic, protected JSON files for captures and voice plans. Draft directory is excluded from backup. Monotonic revisions reject stale writes; parsed plan/row IDs and per-operation completion state survive interruption.
- `CorrectionMemoryStore.swift`: persistent actor-owned normalized-name lookup. Remembers confirmed names/categories/locations, never dates. Reapplied suggestions remain flagged for review.
- `AIEnvironment.swift`: app-lifetime dependency ownership. Capture queue and voice draft survive sheet dismissal. Services are shared by both visual themes; no database models are sent across actors.
- `Features/Capture/CameraController.swift`: AVFoundation photo capture with serial configuration/capture queue, retained per-shot completions and live preview. Camera readiness is independent of cloud processing. Permission-generation guards prevent late callbacks from restarting a dismissed camera.
- `ImageProcessor.swift`: ImageIO orientation-aware 1600px thumbnail/JPEG compression, metadata stripping and Apple Vision accurate OCR on an actor. JPEG uploads are capped at 2 MB, below Worker's 4 MiB wire/3 MiB decoded limits. Raw imports above 25 MB are rejected; up to 24 unfinished drafts are accepted. OCR failure still allows cloud parsing/manual review.
- `CaptureSessionModel.swift`: saves a photo before processing; serial compression/OCR/cloud queue leaves the shutter available. Local OCR is saved before upload. Offline/quota/auth errors preserve the image/text and manual-review suggestions. Interrupted jobs become explicit retries, never automatic paid retries on relaunch. Retrying cloud parsing replaces unconfirmed suggestions; retry is disabled after any row has been committed.
- `CaptureScreen.swift`: continuous capture, multi-image PhotosPicker (12 at a time), queue/draft recovery, source/evidence display, inline review and one-tap Confirm All after valid fields exist. Duplicate names across inventory and unfinished drafts are flagged but kept as separate batches. Finished drafts remain removable; deleting a local draft never deletes added inventory items.
- `ReviewRowEditor.swift`: editable name, quantity, category, location, value and tracking interval. Printed/receipt/estimated/none provenance remains explicit. Unknown expiry is not invented; a tracking end must be selected, or an explicit cycle duration can supply an estimated end. Receipt purchase dates never become expiry dates. Printed date-only candidates use local end-of-day in the capture's saved timezone; invalid dates are rejected. Manually changing the tracking end changes the inventory date badge to estimated while preserving original provenance metadata.
- `Features/Voice/SpeechController.swift`: microphone/Speech authorization, on-device-only recognition, incremental transcript callbacks and explicit audio/tap/task cleanup. No supported on-device language means text entry stays usable. Recording stops on dismissal/background; session tokens discard stale callbacks. Dictation appends to existing text; editing resumes after recording stops.
- `VoiceCommandModel.swift` and `VoiceScreen.swift`: editable/pasted text, saved transcript, compact active inventory summary (up to 200), Worker plan, automatic application of clear unflagged valid Add/Update/Query, and selected-batch confirmation for ambiguous/destructive changes. All Consume/Discard/Reset operations require confirmation even if a server response incorrectly clears its flag. A modified transcript disables the old plan. Query displays a local active-inventory summary; it does not claim semantic AI filtering or mutate item state.
- `OperationPlanner.swift`: deterministic mapping into the existing six atomic operations. Unknown targets, missing fields, non-cycle Reset, invalid quantities and stale states cannot mutate the store. Partial Update/Reset requests are rejected rather than silently affecting a whole batch; partial Consume/Discard are supported. Multi-operation plans commit one atomic operation at a time; successful progress is saved and every operation is undoable separately.

## Changes to the existing engine

`TrackedItem.sourceMetadata` stores the confirmed Worker source DTO as optional Data. ItemSnapshot includes it and defaults absent legacy metadata to nil. Bundle ID/App Group are unchanged.

Consume/Discard now take an optional quantity (existing whole-batch calls retain their behavior). Partial resolution leaves the remaining quantity active, allocates total batch value proportionally, and stores a separate resolution snapshot in OperationLog for monthly history. Full resolution preserves existing behavior. Undo restores quantity, value and state; no automatic deletion occurs at 0%.

`OperationLog.requestID` makes recovered commands idempotent, including when an operation was committed just before a draft checkpoint failed. Repeating an already-undone request is not an implicit redo. `OperationLog.resolution` records partial-history slices; older logs still use their after snapshot. History uses the resolution snapshot and excludes undone events. New optional attributes have nil defaults; on-device SwiftData migration remains a Mac/device verification item.

`ItemOperations.applyPatch` applies name/quantity/location/Freeze changes as one logged Update, preserving Freeze/thaw date math. InventoryViewModel exposes these operations to the planner and continues using the existing Undo banner. Capture row IDs and NL pending-operation IDs are generated locally, never supplied by AI. Accepted Add, Update, Consume, Discard, Reset and Query all pass through ItemOperations.

## Exact privacy/configuration changes

Info.plist remains generated (`GENERATE_INFOPLIST_FILE: YES`). `project.yml` adds:

- `INFOPLIST_KEY_NSMicrophoneUsageDescription`: "LifeBar uses the microphone for on-device voice commands."
- `INFOPLIST_KEY_NSSpeechRecognitionUsageDescription`: "LifeBar transcribes voice commands on device so you can review them before applying changes."
- `INFOPLIST_KEY_NSPhotoLibraryUsageDescription`: "LifeBar imports only the photos you select to read product labels and receipts."

The existing NSCameraUsageDescription is retained. PhotosPicker uses user-selected access; the app does not request unrestricted library access or save photos back to the library.

Both XcodeGen's entitlement properties and LifeBar.entitlements now contain `com.apple.developer.devicecheck.appattest-environment = $(APP_ATTEST_ENVIRONMENT)`. Debug sets `development`; Release sets `production`. Enable App Attest and the existing App Group for the App ID in your Apple account, select the team, and use provisioning profiles with both capabilities.

All new Swift files are under existing recursive LifeBar/Shared/LifeBarTests source roots; no new target, SPM dependency, widget or paywall is added. The static audit's allowed SDK imports and permission/capability checks were extended.

## Required deployment configuration and trust boundary

Configure the deployed Worker origin and shared secret in AI Settings. The Worker intentionally rejects requests without real attestation. Stable device UUID alone does not grant access. No test credentials, fake assertions or Pro overrides are present in production code.

Phase 3A provided a **trusted Apple verification hook**, not a deployed enrollment/challenge server. This iOS implementation supplies a concrete enrollment protocol for that external service. The service must implement these endpoints at the configured verifier origin (distinct from Worker routes):

1. `POST /v1/app-attest/challenge` with `{purpose:"enrollment"|"assertion", deviceId, keyId, bodyHash, path, method:"POST"}`. Return `{id:string, challenge:string}` with a short-lived cryptographically random nonce and server-side one-time challenge record bound to all supplied fields. Rate-limit enrollment/challenges. Enrollment uses empty bodyHash/path.
2. The client encodes sorted-key clientData JSON `{purpose,deviceId,keyId,challengeId,challenge,method,path,bodyHash}` and hashes those exact bytes with SHA-256.
3. `POST /v1/app-attest/register` with `{deviceId,keyId,attestation:base64,clientData:base64}`. Validate Apple attestation chain, nonce, Team ID/bundle, key ID, environment and challenge freshness; register the device/key binding, then return 2xx JSON (an empty object is sufficient). Never bind identities based only on an unverified UUID.
4. Each parsing request calls Apple's generateAssertion using the clientData hash and sends `X-App-Attest = base64(JSON{keyId,assertion:base64,clientData:base64})` and `X-Device-ID` to the Worker. The Worker's existing RemoteAppleVerifier POST carries that opaque assertion alongside its independently calculated raw-body SHA-256, method/path/device ID.
5. The verifier must decode this envelope, validate the signature/counter, compare every bound field with the Worker's verification context, and atomically consume the challenge/prevent replay. It must enforce Apple environment/bundle/team and only grant Pro after real entitlement verification. Worker-to-verifier calls use the existing APPLE_VERIFIER_SECRET; do not expose that secret to iOS. Public challenge/register endpoints must not use that server-only secret.

Enrollment/challenge endpoints must be deployed by the operator; this branch does not pretend they exist inside the Worker. Real cloud use is blocked until the deployed verifier implements this contract. Simulator devices generally cannot create App Attest assertions; use mocked client tests plus a provisioned physical iPhone for the real end-to-end path. If the app's attestation key is invalidated (e.g. reinstall), use the developer enrollment-reset row and enroll again. The verifier owns anti-reenrollment/identity policy, challenge expiry and quotas; resetting local enrollment does not reset the device UUID.

Subscriptions remain a `SubscriptionCredentialProviding` stub returning nil; QuotaStore displays only Worker-reported limits/status. Phase 5 may inject a real StoreKit JWS provider. No StoreKit API or paywall was added.

## Static checks and tests

Linux execution: configuration/permission/entitlement/source-reference audit, Swift grammar parser, and git whitespace checks. **No Swift compiler, xcodegen, xcodebuild, swift test or Simulator command was executed.** Syntax parsing does not check SDK overloads, macro expansion, actor conformance or runtime behavior.

Added 15 XCTest methods in Phase3BTests.swift (48 total methods in the source tree):

1. Vision decoding, exact request bytes, quota persistence and provider metadata.
2. All six NL operation discriminators and Update field alignment.
3. HTTP 429 typed error, retry timing and quota recording.
4. Offline/timeout mapping through mocked URLProtocol.
5. Invalid/unverified quota header rejection.
6. Voice draft autosave/recovery after mocked network failure.
7. Interrupted capture recovery and stale voice-write rejection.
8. Persistent correction-memory application without date changes.
9. Partial Consume/Discard value allocation, history and Undo.
10. Request replay prevention before/after Undo.
11. Six-operation mapping and confirmation gating.
12. Local OCR receipt filtering without invented expiry.
13. Receipt vs printed dates, local end-of-day and source metadata.
14. Capture network failure preserving compressed image/recoverable draft (synthetic image, mock API).
15. Malformed/Delete operation rejection.

These tests were **added, not run** in Linux. On Mac, use the README build/test commands. Then verify on a physical iPhone: denied permissions/text fallback; rapid shots during slow/offline parsing; 12-photo import; app kill during upload/commit and safe recovery; 429 with retained drafts; duplicate batches; invalid/past dates; corrections on a later scan; live speech stop/background; changed transcripts and multi-intent plans; partial quantities, history and Undo; real App Attest enrollment/challenge replay rejection; both themes, VoiceOver and Dynamic Type.

## Remaining operational limits

Drafts are app-private protected files, not encrypted independently of iOS data protection. Completed capture drafts are retained until explicitly removed. Corrupt draft/correction files report recovery errors rather than silently discarding data. Cloud errors are not automatically retried or refunded; retry is user-initiated. An accepted multi-operation plan is not one cross-operation transaction; earlier successful operations remain recorded and undoable if a later one fails. History/photo retention and cross-process widget coordination remain future work.
