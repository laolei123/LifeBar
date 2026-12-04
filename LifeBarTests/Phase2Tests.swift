import XCTest
import SwiftData
@testable import LifeBar

@MainActor
final class Phase2Tests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private func item(name: String = "Milk", category: ItemCategory = .food) -> ItemSnapshot {
        ItemSnapshot(TrackedItem(name: name, category: category, icon: "food", lifespanDays: 10, start: now.addingDays(-9)))
    }

    func testThemeDefaultsAndPersistenceAreIndependentOfData() throws {
        let suite = "LifeBarTheme-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let theme = ThemeManager(defaults: defaults)
        XCTAssertEqual(theme.theme, .minimalist)
        XCTAssertTrue(theme.hapticsEnabled)
        let original = item()
        let progress = original.progress(at: now)
        theme.theme = .pixel
        theme.hapticsEnabled = false
        let restored = ThemeManager(defaults: defaults)
        XCTAssertEqual(restored.theme, .pixel)
        XCTAssertFalse(restored.hapticsEnabled)
        XCTAssertEqual(original.progress(at: now), progress)
        XCTAssertEqual(restored.cornerRadius, 2)
        defaults.set("pixel", forKey: DefaultsKey.selectedTheme)
        XCTAssertEqual(ThemeManager(defaults: defaults).theme, .pixel)
        defaults.set("unknown", forKey: DefaultsKey.selectedTheme)
        XCTAssertEqual(ThemeManager(defaults: defaults).theme, .minimalist)
    }

    func testFilteringKeepsSeparateBatchesAndCombinesFilters() {
        let first = item()
        var second = item(name: "MILK")
        second.storageLocationRaw = StorageLocation.freezer.rawValue
        let gear = item(name: "Milk filter", category: .gear)
        let data = [first, second, gear]
        XCTAssertEqual(InventoryFilter(search: " milk ", category: .food).apply(to: data, at: now).count, 2)
        XCTAssertEqual(InventoryFilter(search: "milk", category: .food, location: .freezer)
            .apply(to: data, at: now).map(\.id), [second.id])
        XCTAssertTrue(InventoryFilter(search: "unknown").apply(to: data, at: now).isEmpty)
        XCTAssertNotEqual(first.id, second.id)
    }

    func testTodayIncludesExpiredAndDueCyclesButExcludesFrozenResolvedAndHealthy() {
        var expired = item(name: "Expired")
        expired.expiryDate = now.addingDays(-1)
        var frozen = item(name: "Frozen")
        frozen.isFrozen = true
        frozen.frozenAt = now.addingTimeInterval(-60)
        var resolved = item(name: "Resolved")
        resolved.statusRaw = ItemStatus.consumed.rawValue
        resolved.resolvedAt = now
        let healthy = ItemSnapshot(TrackedItem(name: "New", category: .food, icon: "food", lifespanDays: 30, start: now))
        let dueCycle = item(name: "Filter", category: .gear)
        let result = InventoryFilter().apply(to: [healthy, frozen, dueCycle, expired, resolved], at: now, urgentOnly: true)
        XCTAssertEqual(result.map(\.id), [expired.id, dueCycle.id])
        XCTAssertEqual(expired.status, .active)
    }

    func testDateBadgesDistinguishLabelEstimateCycleAndPause() {
        var value = item()
        XCTAssertEqual(value.dateBadge, "Estimated expiry")
        value.dateBasisRaw = DateBasis.actual.rawValue
        XCTAssertEqual(value.dateBadge, "Label expiry")
        value.lifeBarTypeRaw = LifeBarType.cycle.rawValue
        XCTAssertEqual(value.dateBadge, "Cycle due · estimated")
        value.isFrozen = true
        XCTAssertEqual(value.dateBadge, "Paused · thaw to recalculate")
    }

    func testMonthlySummaryExcludesSamplesOtherMonthsAndActiveItems() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let interval = try XCTUnwrap(calendar.dateInterval(of: .month, for: now))
        var consumed = item()
        consumed.statusRaw = ItemStatus.consumed.rawValue
        consumed.resolvedAt = interval.start
        consumed.estimatedPrice = 12
        consumed.quantity = 3 // Batch value must not be multiplied again.
        var discarded = consumed
        discarded.id = UUID()
        discarded.statusRaw = ItemStatus.discarded.rawValue
        discarded.estimatedPrice = 4
        var sample = consumed
        sample.isSample = true
        var nextMonth = consumed
        nextMonth.resolvedAt = interval.end
        var previousMonth = consumed
        previousMonth.resolvedAt = interval.start.addingTimeInterval(-1)
        let summary = MonthlyValueSummary(items: [consumed, discarded, sample, nextMonth, previousMonth, item()],
                                          month: now, calendar: calendar)
        XCTAssertEqual(summary.utilized, 12)
        XCTAssertEqual(summary.waste, 4)
    }

    func testTombstoneUsesRecordedDiscardDateAndNeutralLanguage() {
        var value = item(name: "Spinach")
        value.statusRaw = ItemStatus.discarded.rawValue
        value.resolvedAt = now
        let content = TombstoneContent(item: value)
        XCTAssertEqual(content.name, "Spinach")
        XCTAssertEqual(content.date, now)
        XCTAssertEqual(content.epitaph, "Gone from the shelf. Remembered in the fridge.")
    }

    func testPhase1SnapshotsDecodeWithNewFieldDefaults() throws {
        let data = try JSONEncoder().encode(item())
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["quantity", "storageLocationRaw", "dateBasisRaw"] { object.removeValue(forKey: key) }
        let legacy = try JSONDecoder().decode(ItemSnapshot.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(legacy.quantity, 1)
        XCTAssertEqual(legacy.location, .fridge)
        XCTAssertEqual(legacy.dateBasisRaw, DateBasis.estimated.rawValue)
    }

    func testNewFieldsRoundTripThroughUpdateAndUndo() throws {
        let container = SharedModelContainer.inMemory()
        let service = ItemOperations(container: container)
        let original = item()
        try service.execute(.add(original))
        var edit = original
        edit.quantity = 2.5
        edit.storageLocationRaw = StorageLocation.pantry.rawValue
        edit.dateBasisRaw = DateBasis.actual.rawValue
        try service.execute(.update(edit))
        XCTAssertEqual(try service.execute(.query), [edit])
        XCTAssertTrue(try service.undo()) // Query.
        XCTAssertTrue(try service.undo()) // Update.
        XCTAssertEqual(try service.execute(.query), [original])
        edit.quantity = 0
        XCTAssertThrowsError(try service.execute(.update(edit)))
    }

    func testViewModelActionsRefreshToastAndUndoWithoutQueryInterference() throws {
        let container = SharedModelContainer.inMemory()
        let model = InventoryViewModel()
        model.connect(to: container, seed: false)
        let original = item()
        XCTAssertTrue(model.perform(.add(original), message: "Added"))
        XCTAssertEqual(model.items, [original])
        XCTAssertEqual(model.toast?.message, "Added")
        model.reload()
        model.undo()
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertNil(model.toast)
        XCTAssertFalse(model.perform(.discard(UUID()), message: "Discarded"))
        XCTAssertNotNil(model.errorMessage)
        XCTAssertNil(model.toast)
    }

    func testSampleResetKeepsRealItemsAndTheirUndoHistory() throws {
        let container = SharedModelContainer.inMemory()
        let suite = "LifeBarSamples-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = InventoryViewModel(defaults: defaults)
        model.connect(to: container, seed: false)
        let original = item()
        XCTAssertTrue(model.perform(.add(original), message: "Added"))
        model.resetSamples()
        XCTAssertEqual(model.items.filter(\.isSample).count, 4)
        let sample = try XCTUnwrap(model.items.first(where: \.isSample))
        XCTAssertTrue(model.perform(.consume(sample.id), message: "Consumed"))
        model.resetSamples()
        XCTAssertEqual(model.items.filter(\.isSample).count, 4)
        XCTAssertEqual(model.items.filter { !$0.isSample }, [original])
        model.undo() // Sample history was removed; the real Add remains undoable.
        XCTAssertEqual(model.items.filter { !$0.isSample }.count, 0)
        XCTAssertEqual(model.items.count, 4)
    }
    func testHistoryRetainsConsumptionAfterResetAndRespectsUndo() throws {
        let container = SharedModelContainer.inMemory()
        let model = InventoryViewModel()
        model.connect(to: container, seed: false)
        let cycle = item(name: "Filter", category: .gear)
        XCTAssertTrue(model.perform(.add(cycle), message: "Added"))
        XCTAssertTrue(model.perform(.consume(cycle.id), message: "Consumed"))
        XCTAssertEqual(model.history.count, 1)
        XCTAssertTrue(model.perform(.reset(cycle.id), message: "Reset"))
        XCTAssertEqual(model.items.first?.status, .active)
        XCTAssertEqual(model.history.count, 1)
        model.undo() // Undo Reset: consumption is still recorded exactly once.
        XCTAssertEqual(model.history.count, 1)
        model.undo() // Undo Consume.
        XCTAssertTrue(model.history.isEmpty)
    }

    func testPresetLocationsAndCount() throws {
        XCTAssertGreaterThanOrEqual(PresetCatalog.all.count, 40)
        for (id, location) in [("rice", StorageLocation.pantry), ("frozen_peas", .freezer), ("mascara", .cosmetics)] {
            let preset = try XCTUnwrap(PresetCatalog.preset(id: id))
            XCTAssertEqual(ItemSnapshot(preset.makeItem()).location, location)
        }
    }

}
