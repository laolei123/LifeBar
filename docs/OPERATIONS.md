# MVP operations and recovery

The UI uses `MVPItemService`: add, edit, complete, record/correct opening, confirm presence, complete/reset a routine and Undo. No quantities or calibration are required. `InputValidator` maps structured intents into those same transactional commands and blocks partial-consumption/calibration/usage input. Replenishment input means a Cycle reset, not an exact quantity refill.

`ItemOperations` keeps the existing serialized main-app writer, non-autosaving context, whole-batch validation, one save and one durable Undo. Any pre-save failure rolls back all items/logs/assets/facts. Undo checks all expected after states before restoring anything. Read-only queries never occupy Undo; old Query logs are skipped. Revisions reject stale full-record edits.

One voice request may add items, finish others, correct yesterday's opening date and reset a filter. Product/date ambiguity is resolved before saving. Duplicate named batches are not silently merged. The voice review shows all proposed changes together; meaningful ambiguity starts unselected. Clear item references do not ask for additional per-field forms.

Return after absence: choose which old items are gone and which are still present. Gone records have unknown actual dates unless explicitly provided, and `noLongerPresent` is not evidence of utilized value. Still-present items retain all dates. No missing daily events or consumption history is reconstructed.

Input drafts remain editable on failure/offline/permission denial. App-recorded request IDs are durable receipts, including after Undo. A reopened committed draft is detected before editing, preventing accidental replay after a crash. Cleanup failures cannot turn a committed change into a reported failed transaction. A deliberate repeat needs a new request ID.

Old quantity/refill/usage/merge commands remain low-level compatibility APIs and retain their regression tests. They are excluded from the new UI/input path, not erased from historical data. Counter data is preserved when editing legacy items.

Images remain hash-addressed, new logs avoid image byte multiplication, and reversed facts remain retained. No automatic destructive retention policy exists. Extensions must not write directly until a tested cross-process queue/reconciliation layer is integrated.
