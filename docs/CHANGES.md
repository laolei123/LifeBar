# Phase 1.5 file manifest

Branch: `refactor/phase1-5-universal`, based on Phase 1 `main` (`3f2357f`).

## Created

- `LifeBarTests/InputAndReminderTests.swift`
- `LifeBarTests/PersistenceMigrationTests.swift`
- `LifeBarTests/UniversalLifecycleTests.swift`
- `LifeBarTests/UniversalOperationsTests.swift`
- `Shared/Input/InputApplicationService.swift`
- `Shared/Input/InputDraftStore.swift`
- `Shared/Input/StructuredInput.swift`
- `Shared/Lifecycle/ConsumptionLearning.swift`
- `Shared/Lifecycle/LifecycleEngine.swift`
- `Shared/Lifecycle/LifecycleRecord.swift`
- `Shared/Lifecycle/LifecycleValidation.swift`
- `Shared/Persistence/ItemAssets.swift`
- `Shared/Persistence/Phase15Migration.swift`
- `Shared/Reminders/ReminderPolicy.swift`
- `Shared/Theme/ThemeConfiguration.swift`
- `docs/ARCHITECTURE.md`
- `docs/CHANGES.md`
- `docs/DATA_MODEL.md`
- `docs/LIFECYCLE.md`
- `docs/MIGRATION.md`
- `docs/OPERATIONS.md`
- `docs/PROVENANCE.md`
- `docs/VERIFICATION.md`
- `scripts/check_phase15_contracts.py`
- `scripts/check_swift_syntax.py`

## Modified

- `.gitignore`
- `AUDIT.md`
- `LifeBar/App/RootView.swift`
- `LifeBarTests/ItemOperationsTests.swift`
- `LifeBarTests/LifeBarCoreTests.swift`
- `LifeBarTests/LifeBarDateTests.swift`
- `README.md`
- `Shared/Catalog/ItemPreset.swift`
- `Shared/Catalog/PresetCatalog.swift`
- `Shared/Config/Config.swift`
- `Shared/Models/ItemEnums.swift`
- `Shared/Models/OperationLog.swift`
- `Shared/Models/TrackedItem+HP.swift`
- `Shared/Models/TrackedItem.swift`
- `Shared/Persistence/AppGroupDefaults.swift`
- `Shared/Persistence/SharedModelContainer.swift`
- `Shared/Seed/SampleFridgeSeeder.swift`
- `Shared/Services/ItemOperations.swift`
- `project.yml`

## Removed

No files removed. Three regression method names changed to reflect intentional freeze/storage semantics. Fixed local paywall constants and the client shared-secret placeholder were removed; earlier feature branches are preserved.
