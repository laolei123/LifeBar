# Simplified MVP file manifest

Branch: `refactor/mvp-simplification`, based on `4d7c2ed`. No user database, old record, history or Undo payload was deleted. Other feature branches remain preserved.

## Created

- `LifeBar/App/ManualItemEditor.swift`
- `LifeBar/Components/TimeLifeBar.swift`
- `LifeBar/Features/Voice/QuickCommandSheet.swift`
- `LifeBar/Features/Voice/SpeechController.swift`
- `LifeBarTests/MVPSimplificationTests.swift`
- `Shared/Compatibility/LegacyQuantityEngine.swift`
- `Shared/Input/LocalCommandParser.swift`
- `Shared/Lifecycle/CompletionTiming.swift`
- `Shared/Services/MVPItemService.swift`
- `Shared/Services/ManualItemDraft.swift`
- `docs/MVP_ACCEPTANCE.md`
- `scripts/check_mvp_contracts.py`

## Modified

- `AUDIT.md`
- `LifeBar/App/RootView.swift`
- `LifeBarTests/InputAndReminderTests.swift`
- `LifeBarTests/PersistenceMigrationTests.swift`
- `LifeBarTests/UniversalLifecycleTests.swift`
- `README.md`
- `Shared/Input/StructuredInput.swift`
- `Shared/Lifecycle/LifecycleEngine.swift`
- `Shared/Lifecycle/LifecycleRecord.swift`
- `Shared/Lifecycle/LifecycleValidation.swift`
- `Shared/Models/ItemEnums.swift`
- `Shared/Reminders/ReminderPolicy.swift`
- `Shared/Services/ItemOperations.swift`
- `docs/ARCHITECTURE.md`
- `docs/CHANGES.md`
- `docs/DATA_MODEL.md`
- `docs/LIFECYCLE.md`
- `docs/MIGRATION.md`
- `docs/OPERATIONS.md`
- `docs/PROVENANCE.md`
- `docs/VERIFICATION.md`
- `project.yml`

## Moved

- `Shared/Lifecycle/ConsumptionLearning.swift` → `Shared/Compatibility/ConsumptionLearning.swift`

## Removed

None.

The original quantitative tests remain compatibility regressions. No XCTest methods were removed; 22 new methods bring the written total to 129. Native Speech code was reused from the preserved Phase 3B branch and decoupled from its old Worker error type.
