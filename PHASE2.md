# Phase 2 — dual-theme UI and core flows

## Architecture and files

- `LifeBar/Theme/ThemeManager.swift`: observable, injectable UserDefaults-backed theme/haptic preferences, semantic colors, typography and border tokens. Minimalist is the default; legacy Phase 1 theme identifiers remain readable. Haptic feedback uses UIKit's soft impact and can be disabled.
- `LifeBar/App/RootView.swift`: three-tab shell, one sheet router, global Add / Presets / Snap / Say bar, shared state injection, foreground refresh and minute-based date redraws.
- `LifeBar/Components/LifeBarComponents.swift`: shared row, continuous/20-block gauge, themed cards and Undo notice. Both themes render the same views. Reduced Motion suppresses bar animation; labels expose percentage to VoiceOver. Empty gauges are gray.
- `LifeBar/Features/InventoryViewModel.swift`: MainActor coordinator; all user mutations call Phase 1 ItemOperations. Fresh contexts load value snapshots after writes, avoiding stale SwiftData identities in different contexts. Passive refresh does not add Query records or mask Undo. Errors and Undo are presented both in tabs and sheets.
- `InventoryScreen.swift`: Today urgency ordering and check-in; My Items search/category/location filters. Rows retain distinct UUID batches, identify duplicate-name batches, expose one-tap Consume, and provide explicit (no full swipe) Consume/Discard/Freeze/Reset gestures. Frozen items are excluded from Today.
- `ItemEditor.swift`: validated add/edit fields, quantity, total batch value, location, actual-label vs estimated dates, interval dates, Reset duration, unopened lifespan and logged Freeze/Open/Reset/Consume/Discard. Unsaved field edits disable immediate quick actions to prevent lost drafts. Opening is one-way; use Undo to restore unopened state.
- `QuickFlows.swift`: 44 one-tap presets, Still Here/Consumed/Discarded check-in, theme/haptic settings, sample-only reset, future Pro row and Camera/Voice stub sheets. Still Here uses Query and never resets dates or claims safety. No permissions or real camera, microphone, cloud AI or purchasing calls are made.
- `HistoryScreen.swift`: month navigation, utilized value vs recorded waste (USD), consumed/discarded filters, Fun Share Cards in both themes. ImageRenderer produces fixed-width artwork for an Image ShareLink with share preview. Rendering failure offers Retry. Cycle items can start a new cycle from History.
- `Shared/Models/ShareCardPayload.swift` and `LifeBarTests/ShareCardTests.swift`: event-time card data, monthly receipts and artwork-slot mappings.
- `Shared/Models/InventoryLogic.swift`: theme-free inventory filtering, date badges, monthly summaries, share-card payloads and resolution-event history.
- `LifeBarTests/Phase2Tests.swift`: tests covering theme persistence/fallback, filters/batches, urgency, date-source labels, monthly boundaries/sample exclusion, old snapshot decoding, new-field Undo, view-model refresh/Undo/errors, sample reset isolation, resolution history after cycle reset, and preset locations.

## Phase 1 changes

TrackedItem now persists quantity (default 1), storageLocationRaw (default Fridge) and dateBasisRaw (default Estimated). Existing snapshot history decodes these defaults, and new snapshots include them so Undo restores all fields. Operation validation rejects nonpositive/nonfinite quantities and unknown location/date-source values. Fields have schema defaults for lightweight migration; actual on-device migration remains unverified. Existing gear records default to Fridge until edited; this avoids guessing a historical storage location.

Presets now number 44, including pantry/freezer examples, and select sensible default locations. Existing CoreTests count expectations were updated. The business calculation engine, bundle IDs and App Group remain unchanged.

History is derived from non-undone Consume/Discard operation snapshots rather than only current item rows, so Reset does not erase previous utilization. Current resolved rows without logs remain visible as a legacy fallback. Sample reset removes only sample batches and logs that reference them, then seeds four new samples in one save. Real items and their operation history are preserved. Sample bootstrap/reset is demo maintenance, not undoable user history.

`project.yml` already recursively includes `LifeBar`, `Shared`, and `LifeBarTests`: every added Swift file is inside those roots, so no target membership changes were needed. No third-party iOS dependencies were added.

## Static verification

Executed successfully on Linux:

- `python3 scripts/static_audit.py`: YAML, sources, targets, schemes, entitlements, bundle hierarchy and schema inventory.
- `python scripts/check_swift_syntax.py` with tree-sitter 0.27.0 / tree-sitter-swift 0.7.4: Swift grammar parsing only.
- `git diff --check`.

There are 26 Swift files and 33 XCTest methods in the resulting source tree. **XCTest was not executed.** No xcodegen, xcodebuild, swift test or Simulator commands were invoked. Grammar parsing cannot check Apple SDK overloads, actor conformance, SwiftUI type inference or SwiftData macro expansion. Successful macOS builds/tests and a visual pass are still required before merge/release.

## Mac acceptance checklist

Use the generation and test commands in README.md, then verify:

1. Fresh launch displays four samples. Both themes switch immediately without changing dates or progress; relaunch preserves theme/haptics.
2. Add manually, then use two taps on the same preset. Both batches remain visible. Combine search/category/location filters; clear them and verify inventory is unchanged.
3. Edit quantity, value, location and exact dates; cancel saves nothing; invalid dates/values cannot save. Label expiry, estimated expiry and cycle due remain distinct.
4. Consume/Discard/Reset from rows, editor and check-in. Undo within each sheet and after dismissal; verify item, history and monthly totals restore together. Refreshing or switching themes must not mask Undo.
5. Freeze, wait, thaw; percentage stays fixed while frozen. Open a sealed item near expiry and verify the date does not extend. Verify expired items remain visible and cannot be frozen/opened.
6. Consume a cycle item, start the next cycle from History; prior utilization remains recorded. Undo Reset then Undo Consume and inspect totals.
7. Share a discarded-item card in each theme. Check long names, VoiceOver, largest text sizes, light/dark appearance, Reduce Motion and small iPhone layouts.
8. Reset samples while real batches and history exist; real data remains unchanged. Camera/Voice show only stubs; Pro cannot initiate a purchase.

Remaining inherited limits: no cross-process writer coordination (no widget extension yet), no history/photo snapshot retention policy, and no currency conversion (all entered batch values are explicitly USD).
