# Device acceptance plan — targets, not achieved results

No device timings or hardware/accessibility observations have been collected in this Linux task. Do not convert the tests below into production-readiness claims without actual device evidence.

| Representative task | Target | What to measure |
| --- | --- | --- |
| Save a simple item | ~3 seconds | App opening, entry, correction, save and feedback |
| Add ten ordinary grocery items by voice/photo/receipt | <=30 seconds | Capture/transcription/recognition, review, corrections, saving; photo/receipt integration is still pending here |
| Complete an item | One interaction, ~1 second | Tap, visible state, feedback, Undo availability |
| Modify multiple items | One utterance | Reference resolution, useful confirmations, one atomic save and Undo |
| Return after two weeks | <=60 seconds | Correctly choose gone/present items without reconstructing events |
| Correct and Undo | Immediate | Name/date correction, whole-batch restoration and conflict behavior |
| Basic manual management offline | Fully usable | Add/edit dates/windows/open/complete/reset/relaunch, with no cloud login or service |

Run the same tasks with pen/paper and Apple Notes using the same item set and equivalent starting state. Record full elapsed time, taps/questions, recognition errors, correction effort, user-reported mental effort and recovery success. Repeat with representative users; report distributions, not one best demo. Keep results locally without household images/documents or transcripts in analytics by default.

Required device matrix: a supported iOS 17 device and a current device/OS, English regional/date settings, different time zones and both DST boundaries. Test maximum Dynamic Type, VoiceOver traversal/action labels, dark/light appearance, all four themes, Reduce Motion and haptics disabled. Appearance tokens and grammar checks are not accessibility verification.

Hardware/permission cases: on-device Speech model available/unavailable, mic/Speech denied, interrupted audio, background/dismiss during authorization/recording, no network, crash/relaunch before and after batch commit, duplicate named products and stale edits. Confirm drafts survive failures, applied receipts cannot replay, and unsupported clauses do not partly change the store.

Use the three supplied utterances as fixtures, plus corrections and genuinely ambiguous names. Broad “old groceries are gone” must require selection and must not classify absence as money utilized or fabricate completion dates. “Skincare is still there” must never extend expiry. Verify migration, original product dates, image persistence and old Undo on a whole-container backup.
