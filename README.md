# LifeBar — Phase 4

Local-first SwiftUI + SwiftData iPhone app (iOS 17+, Xcode 16+). No login or network service is needed for Phase 1. Cloud parsing is optional and requires the configured Worker/Apple verifier; purchases remain unimplemented.

## Structure

```text
project.yml                       XcodeGen app/test targets and LifeBar scheme
LifeBar/App/                      App entry and three-tab UI
LifeBar/Theme/                    Shared theme settings and tokens
LifeBar/Components/               Gauge, row, cards, Undo notice
LifeBar/Features/                 Inventory, editor, history, capture/voice, sharing
LifeBarWidget/                    Snapshot-only interactive widget extension
Shared/WidgetBridge/              Lightweight snapshot and action queue
LifeBar/LifeBar.entitlements       group.com.leisir.lifebar
Shared/Config/                    Identifiers and future feature placeholders
Shared/Models/                    TrackedItem, enums, HP math, snapshots, OperationLog
Shared/Services/ItemOperations.swift Six operations, Freeze/Open, durable Undo
Shared/Persistence/               Shared container and preferences
Shared/Catalog/                   44 presets and SF Symbol fallbacks
Shared/Seed/                      Four sample items; safe seed/clear handling
LifeBarTests/                     Core, date, operation, AI, share-card and Phase 4 XCTest suites
scripts/                         Configuration and Swift grammar checks
PHASE2.md                         UI architecture and Mac acceptance checklist
PHASE3B.md                        Capture, voice, API/auth contracts and verification
worker/                          Phase 3A backend contracts and tests
AUDIT.md                          Findings, decisions, verification limits
```

## On a Mac

Install Xcode 16 or newer and XcodeGen, and select the full Xcode installation as the active developer directory. From this repository root:

```sh
brew install xcodegen
xcodegen generate
xcodebuild -list -project LifeBar.xcodeproj
xcrun simctl list devices available
```

Select an available iPhone Simulator UUID from that list, then run:

```sh
mkdir -p TestResults
xcodebuild test \
  -project LifeBar.xcodeproj \
  -scheme LifeBar \
  -destination 'platform=iOS Simulator,id=PASTE_IPHONE_SIMULATOR_UUID_HERE' \
  -resultBundlePath "TestResults/Phase1-$(date +%Y%m%d-%H%M%S).xcresult" \
  CODE_SIGNING_ALLOWED=NO
```

`test` builds the app and tests before running XCTest. To build separately, use the same invocation with `build` instead of `test`, omitting `-resultBundlePath`. For a device build, configure `DEVELOPMENT_TEAM` in `project.yml`, register `com.leisir.lifebar` and `group.com.leisir.lifebar`, and enable the App Group on the App ID. Simulator storage availability and the demo still require manual verification. Generated projects and test results are ignored by Git.

## Widgets and reminders

Phase 4 adds a lightweight App Group JSON bridge, Small/Medium interactive widgets and one consolidated local daily digest. Widget buttons queue guarded requests for the app's normal operation/Undo engine on next foreground; the extension never opens SwiftData. Notifications default off, use a configurable 09:00 time and 1–3-day lead, and plan at most one per day for the next week. See [PHASE4.md](PHASE4.md) for target configuration, queue semantics, permissions, 18 added XCTest methods and Mac/device acceptance checks. Subscriptions/paywalls remain Phase 5.

## Fun Share Cards

History and resolution actions offer Victory, K.O. and Monthly Receipt cards with a shared value payload, Minimalist/Retro Pixel preview, native sharing and 1080×1350 PNG export. Five artwork/texture image sets are intentionally empty and fall back to a styled canvas. See [SHARE_CARD_ASSETS.md](SHARE_CARD_ASSETS.md) for names, dimensions and the optional PNG installer. Values are recorded outcomes, not cash savings; early discards do not claim empty HP.

## Camera, OCR and voice/text

Phase 3B replaces Snap/Say placeholders with AVFoundation capture, multi-photo import, on-device Vision OCR, recoverable review drafts, on-device Speech/text commands and the Worker API client. See [PHASE3B.md](PHASE3B.md) for file descriptions, privacy entries, authentication setup, 15 added XCTest methods and physical-device acceptance checks. Cloud parsing requires a deployed Worker plus a trusted Apple enrollment/challenge verifier; local OCR and drafts remain usable when unavailable. Configure origins/secret in the AI developer settings. Widget support is described above; no StoreKit paywall is implemented.

## UI and shared behavior

See [PHASE2.md](PHASE2.md) for the full feature/file map and Mac acceptance checklist. Minimalist and Retro Pixel use the same screens, inventory coordinator and Phase 1 operation service. Today prioritizes urgent batches; My Items provides search, filters and add/edit; History preserves resolution events through later cycle resets. Camera and Voice now use the Phase 3B flows. A snapshot-only widget extension is included; no purchase flow is implemented.

Progress is date-derived and clamped; expiry never auto-resolves or deletes an item. Freeze pauses time; thaw shifts dates by the paused duration. Opened dates cannot extend the prior deadline. Labels explicitly distinguish product-label expiry, estimated expiry, cycle due and paused countdowns. Quantity and location are persisted and included in Undo. Batch values and monthly totals are explicitly USD, and samples are excluded.

All mutations use Add/Update/Consume/Discard/Reset or Query, with durable Undo and visible errors. Passive UI refreshes don't append Query logs. Sample bootstrap/reset is separate demo maintenance. The app keeps the SwiftData schema; the widget reads a lightweight JSON projection through the same App Group and never opens the database. Shared database failure remains visible instead of creating a private replacement.

## Linux verification

```sh
python3 scripts/static_audit.py  # requires PyYAML
```

This checks configuration and inventory only. Swift compilation, SwiftData macro expansion, simulator launch and XCTest execution have **not** been verified on Linux. Run the Mac commands above and the Phase 4 acceptance checklist before merging. Future widget writes need coordinated operation ordering across processes; this baseline has only a main app writer. Snapshot history currently retains photo bytes and needs a retention policy before large-scale use.
