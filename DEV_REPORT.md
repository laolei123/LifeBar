# Development report — list exports, grounded suggestions and system surfaces

Date: 2026-12-12. Starting synchronized stage 2def66f011f6ba7bdcca8e9aed3259e994b4a5e7. Continuous authorized V1 delivery; next modules do not wait for per-feature acceptance.

- Added selected pending-list plain text/CSV/PDF/image sharing and system printing. CSV quotes commas/newlines and neutralizes formula prefixes; unrelated lists/history are not exported. PDF uses CoreText pagination; system activity sheet supports saving files.
- Added optional grounded shopping suggestions from recorded low/out observations and repeated purchase history. No assumption of current stock, amounts or preferences. Adopt adds a plan; dismiss and adopt support common Undo; ignoring does nothing.
- Added actual UserNotifications authorization/scheduling from existing ReminderPolicy, quiet hours and a conservative period ledger. Schedule replacements serialize; optional failures do not roll back core data.
- Added a WidgetKit extension/target using protected App Group snapshots projected from the existing lifecycle assessment. It never writes the database or infers stock depletion. Hourly timeline progress and explicit date/evidence labels support expiry/replacement tracking; item links return to the existing editor. Unknown progress stays unknown.
- Selectively reused mature phase4 snapshot/scheduling/route patterns, not its mandatory quantity/value models or obsolete engine. No new lifecycle algorithm or test framework. Existing entities/data remain unchanged.

Executed: 114 Worker, 41 portable core/export/suggestion, 38 benchmark-tool tests pass (193 local tests); TypeScript/static/schema and 60-file Swift grammar checks pass. A new fixture initially overrode a low-stock setup; corrected the fixture helper and all 41 tests pass without weakening assertions.

Unexecuted: actual UIKit image/PDF/print output, UserNotifications delivery, WidgetKit timeline/App Group/deep links, Swift compilation/XCTest/disk migration/device testing. Owner has no Mac. Real model calls remain 0, no deployment or extra spend, AI entry remains gated. No native/production success is inferred from source checks.

Next continuous stage: editable web list collaboration, real StoreKit monthly/yearly purchase/restore and verified entitlement forwarding. Hosting, App Store product/legal/pricing configuration and actual Apple/service acceptance must be supplied before release; none will be fabricated. Safety-scan/commit/push and SHA equality checks apply to this stage.
