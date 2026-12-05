# Simplified MVP architecture

This document supersedes the Phase 1.5 four-engine direction. The app is an everyday-life utility, not a quantitative inventory system, chatbot, task manager or game.

## Active path

`PrimaryLifecycleType` has exactly Expiry and Cycle. The pure `LifecycleEngine` reads one primary time model and returns optional time progress, a labeled date/window and calm copy. No active calculation reads quantity, calibration or usage counters. A name-only item can stay unknown indefinitely without a daily tracking habit.

Manual entry -> `ManualItemDraft` / `MVPItemService` -> `ItemOperations` -> SwiftData, history and durable Undo.

Voice/text -> on-device `SpeechController` or editable text -> `LocalCommandParser` / future provider adapter -> `InputProposal` -> local reference/confirmation/evidence validation -> one atomic `executeBatch` -> one Undo. No AI provider has a ModelContext. The local grammar is deliberately bounded; it supports the supplied purchase, mixed-update and catch-up examples but does not claim unrestricted language recognition. Original text remains editable. Review is a single consolidated step, with explicit selection for ambiguous/broad changes.

The existing provider interface still supports cancellation/timeouts, bounded attempts, validation/fallback and draft recovery. It is not connected to a live HTTP provider in this branch. Richer recognition, photo and receipt paths on `feat/phase3b-ios-ai` need DTO translation and review against this simplified contract. Its old quantitative planner must not be merged unchanged.

## Compatibility boundary

The persisted `LifeBarType` still decodes old consumption/usage raw values. This is storage compatibility, not four active product engines. Legacy consumption with recorded dates presents expiry timing; without dates it presents an unknown Cycle. Legacy usage with dates presents the date; without dates it remains unknown. Nothing generates a replacement interval from old usage limits or a stock percentage from elapsed time.

`Shared/Compatibility` retains old calculations and learning for regression coverage/old callers. Old low-level transactional commands remain to avoid destroying functionality and historical compatibility. The MVP facade and input validator do not expose them. Existing tests remain, with quantitative calculation tests explicitly using the compatibility evaluator.

Stable UUIDs, original dates/evidence, image hashes, all old operation payloads and durable Undo are preserved. There is no destructive migration or bulk rewrite of v2 JSON. Main-app-only writes remain serialized; future widgets use a snapshot/action queue, not uncoordinated SwiftData writes.

## Shared experience

All four themes use the same home, optional editor and voice review. Typography follows native Dynamic Type. 8-Bit changes the time-bar rendering; Bloom/Paws use warm accent choices. Haptics can be disabled. No flashing, forced check-ins, streaks, badges or punitive completion language are added. Full illustration/card/motion polish and accessibility testing are still required; accent choices alone do not establish finished themes.

There is no automatic sample insertion in the normal launch flow. Existing sample records remain untouched; preview/sample helpers remain available. The main screen emphasizes quick save and a simple alphabetical list rather than a warning dashboard or inventory filtering tools.

## Priorities

1. Run Mac build/tests, real migration and persistence checks, then hardware dictation and accessibility/device tasks.
2. Integrate the preserved photo/receipt/native capture and richer language adapters through the same batch boundary. No new quantitative form fields.
3. Finish four-theme typography, spacing, contrast and motion on real devices; measure task time and correction effort against Notes/paper.
4. Connect digest delivery and safe widgets/shortcuts. Keep them secondary to input/update quality.
5. Adapt share cards/monthly summaries. Use confirmed outcomes and verified prices/currencies, never infer savings from missing items or estimated shelf life.
