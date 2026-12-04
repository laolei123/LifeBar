# Phase 4 — interactive widgets and local daily digests

## Branch and prerequisites

Created `feat/phase4-widgets-notifications` from `origin/main`. Main was still the Phase 1 baseline, so this branch fast-forwarded the completed Fun Share Cards/Phase 3B history (including Phase 2/3A), then merged the Gemini compatibility update. Main and prior feature branches were not changed. The Phase 4 feature commit follows those prerequisites.

## Targets and files

- `LifeBarWidget` is an embedded iOS 17+ app-extension, bundle ID `com.leisir.lifebar.widget`.
- `project.yml` embeds/signs the extension, without linking it as a library. Both app and widget are listed in the LifeBar scheme build action.
- Both entitlement files declare exactly `group.com.leisir.lifebar`. Only the main app retains App Attest. Global signing team/version settings are inherited.
- Main app uses `LifeBar/Info.plist` plus existing generated build settings (all four camera/microphone/Speech/photo privacy descriptions remain). Its URL types register `lifebar`. Main Info generation remains enabled for the existing generated scene/launch keys.
- Widget uses explicit `LifeBarWidget/Info.plist`, `NSExtensionPointIdentifier = com.apple.widgetkit-extension`, `APPLICATION_EXTENSION_API_ONLY = YES`, `SKIP_INSTALL = YES`, and no camera, speech, AI or subscription code.
- Info.plist and entitlement files are excluded from target resource-source enumeration to avoid duplicate copy steps. Each Info file exists in the repository before generation.
- Main compiles LifeBar/ and Shared/. Widget compiles **only** LifeBarWidget/ and Shared/WidgetBridge/. Tests compile LifeBarTests/ and import the main app. No extension-to-SwiftData dependency exists.

New source files:

```text
Shared/WidgetBridge/
  WidgetSnapshot.swift              Lightweight Codable items/theme, clock and routes
  WidgetSnapshotStore.swift         Atomic JSON snapshot + per-action queue files
LifeBarWidget/
  LifeBarWidget.swift               Provider, timeline, two-family shared view and bars
  WidgetActions.swift               Consume/Reset AppIntents
  WidgetPreviews.swift              Both families in both themes
  Info.plist
  LifeBarWidget.entitlements
LifeBar/Services/Local/
  WidgetProjection.swift            App-only ItemSnapshot -> lightweight WidgetItem
LifeBar/Services/Notifications/
  DigestPlan.swift                  Pure eligibility, copy and calendar-time plans
  NotificationManager.swift        Permission/config state and serialized scheduling
  DigestSettingsSection.swift      Theme-compatible controls and denied-status link
  DigestNotificationDelegate.swift  Quiet foreground delivery and tap routing
LifeBarTests/Phase4Tests.swift       18 new XCTest methods
```

## Snapshot bridge and theme sync

The app remains the sole SwiftData writer. It serializes lightweight active-item projections to `WidgetBridge/snapshot.json` in the App Group using atomic replacement and UntilFirstUserAuthentication file protection. The widget never opens the database. Names, ID, dates, frozen reference, lifecycle, location, date badge, quantity/value fingerprint fields, cached HP/days and summary counts are included; photos, OCR, secrets and AI metadata are excluded.

The projection contains all active items, not just today's top four. This allows future urgency, counts and progress to change while the app is closed. At render time, widgets recompute HP and calendar-day labels using the same pure `LifeBarClock` now used by the app engine. Ordering is HP, deadline, name, UUID; frozen items are excluded from urgency. Urgency matches Today: below 20% or deadline within two duration days. Digest lead time is a separate calendar-day user preference.

Every existing UI mutation path calls InventoryViewModel -> ItemOperations -> reload, which republishes the snapshot and requests `WidgetCenter.reloadAllTimelines()`. This includes AI operations, partial quantities, manual edits, Freeze/Open, sample reset and Undo. ThemeManager's injected change callback persists `minimalist|pixel` in the snapshot and reloads timelines without changing inventory. Tests default to no external bridge/notification effects; production RootView injects them. The root preview opts out of automatic bridge/notification connection.

WidgetSnapshotStore accepts an injected folder for tests. Without App Group access it uses a private caches preview folder and marks `isShared=false`; actions are disabled and the widget asks the user to open LifeBar. It does **not** pretend unrelated per-process fallback folders can sync. The app's existing persistent SwiftData container still requires its App Group; use the in-memory app preview/tests if signing capabilities are unavailable.

## Widget UI, timeline and intents

- Small: up to two urgent items with HP, days/overdue labels and date badges. No urgent items -> “All Fresh!” with the active count. Missing/inaccessible snapshot -> “Open LifeBar”, not a false empty inventory.
- Medium: up to three urgent rows, each with a Consume button for expiry items or Reset for cycle items. Both themes share the same views/data: capsules and semantic colors versus block bars, crisp border, dark background and monospaced styling.
- Provider produces current/hourly entries through next **local calendar midnight**, requests another timeline then, and reloads on app publication/queued actions. WidgetKit may defer requests according to system budgets; exact midnight execution is not guaranteed. Dates/progress are derived, never written daily to SwiftData.
- Small taps open the first item's deep link (or Today if empty); medium rows link to individual items, with the remaining widget area opening Today. `lifebar://today` and `lifebar://item/<UUID>` are the only accepted routes. They navigate/read, never execute mutations. Cold-launch links wait for the app store to connect. Resolved/missing items show guidance to History.

Interactive intents run in the extension with `openAppWhenRun=false`. They queue a request, do not claim it has already been committed, and refresh the widget's “Open to sync”/pending indicator. Each intent carries the **rendered item's fingerprint and snapshot revision**. The queue checks the latest state before accepting the request; the main app checks again before applying it. An outdated widget cannot silently consume a newly edited batch.

Queue entries use one atomic JSON file per deterministic request ID (item/action/rendered revision). Duplicate taps coalesce; different requests cannot overwrite one shared queue array. On app launch/foreground, reconciliation:

1. Checks the operation log for the request ID first (handles crash after database save before queue acknowledgement, including Undo).
2. Verifies active item, lifecycle and expected state. Stale requests move to `Rejected/` for diagnostics and surface a user-visible message; they never overwrite changes.
3. Calls the normal atomic Consume/Reset with that request ID, retaining durable Undo/history and normal notifications/snapshot updates.
4. Removes only the acknowledged request file. A failure leaves unapplied requests queued for retry. A new snapshot after Undo gives a new explicit tap a new request ID; old requests never implicitly redo undone work.

Actions require opening/foregrounding the app to commit. Pending UI explicitly says so. No background multi-process SwiftData writes, new action on deep-link open, or silent optimistic resolution is performed.

## Digest behavior and settings

Reminders default **off**, with a stored 09:00 local time and two-calendar-day lead. Settings offers master enable, local hour/minute, 1/2/3-day lead, permission state, explicit permission request if needed, and a direct iOS notification-settings link if denied. Authorization is requested only by a user enable/allow action, never by ordinary inventory refresh.

DigestPlanner builds up to seven one-shot requests: at most one per local date, only when real, unpaused items fall within that date's lead window or are overdue/due for reset. It excludes samples and future tracking intervals. A single item uses “1 item needs…”; multiple items use “N items need…”, up to three short names and a remainder count. Dates are tracking reminders, never claims about food safety. No recurring notification with stale eligibility/text is used.

NotificationManager updates on inventory changes, foreground, significant clock/time-zone changes and preference edits. Only identifiers prefixed `lifebar.digest.` are replaced; unrelated notifications are preserved. A serialized scheduler chain prevents older asynchronous replacements from overtaking newer ones. A conservative persisted quiet ledger treats a passed planned fire time as used for that local day, preventing a second same-day reminder when the user changes the time. This can skip a reminder if iOS never delivered the original planned one; quiet behavior takes priority over retry spam.

Triggers carry year/month/day/hour/minute derived in the planning zone, with no fixed time-zone component so iOS keeps the chosen local hour after travel. Eligibility/copy is recomputed on the next foreground or significant-time-change event. Disabled/denied/no-eligible-item states remove pending digest requests. The notification delegate suppresses foreground duplicate alerts and routes taps to Today. There is no APNs server, push entitlement, per-item alarm, StoreKit API, paywall or Offer Code implementation.

Local notifications cannot inspect current database state while the app is terminated. Seven days are planned using current data; edits in the app reconcile immediately, while queued widget changes are not database mutations until foreground reconciliation. Open LifeBar to refresh after the planning horizon. OS delivery/Focus settings and widget refresh budgets remain platform-controlled.

## Verification

Linux checks passed: YAML, Info plist properties, privacy descriptions, both entitlement files, app/widget bundle hierarchy, embed dependency, extension-safe flag, target source isolation, all Swift grammar, existing share assets and Git whitespace. No xcodegen, xcodebuild, swift test or Simulator commands were run. These checks cannot establish Apple SDK type correctness, AppIntents extraction, code signing, binary embedding or visual behavior.

18 added XCTest methods cover:

- Snapshot round trip/counts/projection, dynamic sorting/frozen exclusion, theme sync/reload hook.
- Duplicate-tap coalescing, independent queue files, Consume/Reset reconciliation with Undo.
- Stale queued and stale rendered-state rejection, database-save-before-ack replay, safe nonshared fallback.
- Today/item route parsing and rejection of mutation-shaped routes.
- No-eligible digests, singular/plural copy, lead-time filtering, trigger hour/minute and one-per-day IDs.
- DST midnight, denied permission/disable cancellation, same-day quiet ledger, explicit permission request and inventory-empty cancellation.

Source tree totals: **61 Swift files, 75 XCTest methods**. XCTest methods were added but not executed in Linux.

On a Mac, generate/build/test using README commands, set DEVELOPMENT_TEAM, register/provision both bundle IDs and the same App Group, and verify embedding in Xcode. Test both widget families/themes, all-fresh/unconfigured/locked-device states, a stale widget after edits, double taps, queue persistence across app termination, foreground reconciliation, Undo, deep links from cold launch and notification taps, enabled/denied/disabled permissions, lead/time changes, travel/DST, and no duplicate same-day delivery. Add actual widgets to a physical iPhone for AppIntents/system-budget behavior. No production readiness claim replaces those checks.
