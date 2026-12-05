# LifeBar — Phase 1.5

**Everything has a LifeBar. You don’t have to remember it all.**

Local-first, no-login lifecycle management for everyday objects. Native SwiftUI and SwiftData, iOS 17+. This branch refactors the Phase 1 baseline (`3f2357f`) before production UI work. Existing later feature branches are preserved; they need deliberate integration with these changed APIs, not a blind merge.

Name is the only required item input. Expiry, consumption, usage, and recurring cycles are independent of categories. Unknown information remains unknown. Estimates carry sources and ranges. A LifeBar never certifies food or product safety, auto-discards an item, or requires daily recording.

## Source map

```text
LifeBar/App/                  Existing minimal demo; name-only save and durable Undo
LifeBar/LifeBar.entitlements   group.com.leisir.lifebar
Shared/Models/                Stable item IDs, legacy columns, snapshots, operation log
Shared/Lifecycle/             Grouped record, provenance, validation, pure engine, learning
Shared/Services/              Single-writer atomic operations/batches and conflict-aware Undo
Shared/Persistence/           App Group container, migration, image assets, lifecycle facts
Shared/Input/                 Common proposals, validation, provider policy, recoverable drafts
Shared/Reminders/             Pure digest/quiet-hours/snooze/deduplication planning
Shared/Theme/                 Minimal / 8-Bit / Bloom / Paws state and presentation tokens
Shared/Catalog/               40 reference presets; no generated purchased-product expiry
Shared/Seed/                  Clearly marked demonstration items, safely removable
LifeBarTests/                 107 XCTest methods; existing regressions plus new architecture tests
scripts/                      Configuration, grammar and source-contract checks
project.yml                   Recursive app/shared/test sources; iOS 17, Swift 5, Xcode 16
```

Read [architecture](docs/ARCHITECTURE.md), [data model](docs/DATA_MODEL.md), [lifecycle specification](docs/LIFECYCLE.md), [provenance](docs/PROVENANCE.md), [migration](docs/MIGRATION.md), [operations](docs/OPERATIONS.md), [verification and remaining work](docs/VERIFICATION.md), and the [complete file manifest](docs/CHANGES.md).

## Status

Implemented in source: four lifecycle calculations, optional progress, evidence validation, atomic batches and Undo, quantity/usage/storage operations, local statistical estimates, deduplicated images, history events, migration adapter, draft recovery and provider orchestration. These Swift implementations have **not been compiled or runtime-tested** in this Linux environment.

Architecturally prepared: shared input adapters, continuous OCR observations, storage-resource integration, four-theme presentation tokens, reminder scheduling policy, entitlement policy, and system-action request values. These interfaces are not production camera, AI, notification, widget, Siri, or subscription integrations. No fixed 15-item/5-scan limits are enforced locally. Actual future cloud quotas remain server responsibilities.

Production UI, hardware capture, native OCR, barcode recognition, notification delivery, system extensions, StoreKit, attestation, real cloud providers, and a FoodKeeper dataset are not implemented on this branch. No new production screens were built.

## Available Linux verification

```sh
python3 -m pip install PyYAML tree-sitter==0.27.0 tree-sitter-swift==0.7.4
python3 scripts/static_audit.py
python3 scripts/check_phase15_contracts.py
python3 scripts/check_swift_syntax.py
git diff --check
```

These checks inspect source/configuration and parse grammar only. They cannot verify Swift SDK types, macro expansion, actor isolation, SQLite migration, app launch, or XCTest behavior. [Verification](docs/VERIFICATION.md) records actual results and release gates.

## Required verification on macOS

With Xcode 16+ and XcodeGen installed, from the repository root:

```sh
xcode-select -p
xcodegen generate
xcodebuild -list -project LifeBar.xcodeproj
xcrun simctl list devices available
```

Choose an available iPhone Simulator UUID, then run:

```sh
SIMULATOR_ID="PASTE_AVAILABLE_IPHONE_SIMULATOR_UUID"
mkdir -p TestResults
xcodebuild build \
  -project LifeBar.xcodeproj -scheme LifeBar \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  CODE_SIGNING_ALLOWED=NO
xcodebuild test \
  -project LifeBar.xcodeproj -scheme LifeBar \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -resultBundlePath "TestResults/Phase15-$(date +%Y%m%d-%H%M%S).xcresult" \
  CODE_SIGNING_ALLOWED=NO
```

For a signed device/simulator launch, set `DEVELOPMENT_TEAM`, enable `com.leisir.lifebar` and `group.com.leisir.lifebar`, and verify App Group access. Open the generated project, launch the existing demo, save a name-only item, relaunch, exercise operations/Undo, and test a copy of a real Phase 1 App Group store. Never use the only copy of a user's database for migration testing. Do not merge for release until the migration fixtures, full XCTest suite and runtime checks succeed.
