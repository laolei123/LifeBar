# LifeBar — Phase 1 baseline

Local-first SwiftUI + SwiftData iPhone app (iOS 17+, Xcode 16+). No login or network service is needed for Phase 1. AI and purchase configuration are placeholders and are not invoked.

## Structure

```text
project.yml                       XcodeGen app/test targets and LifeBar scheme
LifeBar/App/                      App entry and existing minimal demo
LifeBar/LifeBar.entitlements       group.com.leisir.lifebar
Shared/Config/                    Identifiers and future feature placeholders
Shared/Models/                    TrackedItem, enums, HP math, snapshots, OperationLog
Shared/Services/ItemOperations.swift Six operations, Freeze/Open, durable Undo
Shared/Persistence/               Shared container and preferences
Shared/Catalog/                   40 presets and SF Symbol fallbacks
Shared/Seed/                      Four sample items; safe seed/clear handling
LifeBarTests/                     Core, date, and operation XCTest suites
scripts/static_audit.py            Linux configuration/inventory checks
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

## Baseline behavior

- Explicit `expiry` / `cycle` types; presets default food to expiry and gear to cycle. A type may be set independently of category.
- Percentage = clamped remaining seconds / (expiryDate − createdAt). A duration day is exactly 24 hours, including DST. Labels use calendar-day boundaries; exact deadline controls expiration. Changing time zone never changes percentage.
- Status: healthy >50%; attention 20–50%; expiring soon >0–<20%; expired =0. Frozen is a separate state. Expiration never resolves or deletes an item and does not establish food spoilage.
- Freeze pauses at `frozenAt`; thaw shifts both dates by elapsed freeze time. No arbitrary shelf-life bonus. Opening starts a new interval capped at the previous expiry and rejects frozen, resolved, or expired items.
- `ItemOperations` is MainActor isolated with a dedicated non-autosaving context. Add, Update, Consume, Discard, Reset, Query save one log entry together with changes. Invalid input rolls back. Reset is restricted to cycle items.
- Undo uses complete persisted snapshots, newest outstanding log first (monotonic sequence, independent of wall-clock changes). Query Undo changes no items. Undoing Add deletes only that explicitly added item; other Undo operations restore fields. History is retained; no redo is provided. Conflicting edits or missing targets fail visibly instead of overwriting data.
- The demo has a one-tap Undo toolbar action. Sample bootstrap/clear is separate demo maintenance, not user operation history; clearing samples is intentionally permanent and does not delete real items.
- App and future widget must share both the App Group ID and schema (`TrackedItem`, `OperationLog`). No widget target exists yet. Shared-store failure shows an error instead of silently creating a private database.

## Linux verification

```sh
python3 scripts/static_audit.py  # requires PyYAML
```

This checks configuration and inventory only. Swift compilation, SwiftData macro expansion, simulator launch and XCTest execution have **not** been verified on Linux. Run the Mac commands above before accepting Phase 2 readiness. Future widget writes need coordinated operation ordering across processes; this baseline has only a main app writer. Snapshot history currently retains photo bytes and needs a retention policy before large-scale use.
