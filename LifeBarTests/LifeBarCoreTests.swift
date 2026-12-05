//
//  LifeBarCoreTests.swift
//  LifeBarTests
//

import XCTest
import SwiftData
@testable import LifeBar

final class LifeBarCoreTests: XCTestCase {

    private let day = TrackedItem.secondsPerDay

    // MARK: HP

    func testHPHalfway() {
        let now = Date()
        let item = TrackedItem(name: "Milk", category: .food, icon: "milk",
                               lifespanDays: 10, start: now.addingTimeInterval(-5 * day))
        XCTAssertEqual(item.hpPercentage(at: now) ?? -.infinity, 0.5, accuracy: 0.0001)
        XCTAssertEqual(item.hpLevel(at: now), .warning)
    }

    func testHPClampsAtZeroWhenExpired() {
        let now = Date()
        let item = TrackedItem(name: "Spinach", category: .food, icon: "leafy",
                               lifespanDays: 5, start: now.addingTimeInterval(-8 * day))
        XCTAssertEqual(item.hpPercentage(at: now), 0)
        XCTAssertTrue(item.isExpired(at: now))
        XCTAssertEqual(item.remainingLabel(at: now), "Recorded date reached")
    }

    func testHPLevels() {
        XCTAssertEqual(HPLevel(percentage: 0.51, isFrozen: false), .healthy)
        XCTAssertEqual(HPLevel(percentage: 0.50, isFrozen: false), .warning)
        XCTAssertEqual(HPLevel(percentage: 0.20, isFrozen: false), .warning)
        XCTAssertEqual(HPLevel(percentage: 0.19, isFrozen: false), .critical)
        XCTAssertEqual(HPLevel(percentage: 0.05, isFrozen: true), .frozen)
    }

    func testFrozenDoesNotPauseRecordedDeadline() {
        let start = Date()
        let item = TrackedItem(name: "Chicken", category: .food, icon: "poultry",
                               lifespanDays: 10, start: start)
        // Freezing cannot conceal or extend a recorded product date.
        let frozenAt = start.addingTimeInterval(5 * day)
        item.isFrozen = true
        item.frozenAt = frozenAt

        XCTAssertEqual(item.hpPercentage(at: frozenAt.addingTimeInterval(40 * day)), 0)
        XCTAssertEqual(item.hpLevel(at: frozenAt), .frozen)
    }

    func testUrgencySort() {
        let now = Date()
        let low = TrackedItem(name: "Low", category: .food, icon: "food", lifespanDays: 10, start: now.addingTimeInterval(-9 * day))
        let high = TrackedItem(name: "High", category: .gear, icon: "gear", lifespanDays: 10, start: now)
        XCTAssertEqual([high, low].sortedByUrgency(at: now).map(\.name), ["Low", "High"])
    }

    // MARK: Presets

    func testPresetCatalog() {
        XCTAssertEqual(PresetCatalog.all.count, 40)
        XCTAssertEqual(Set(PresetCatalog.all.map(\.id)).count, 40, "Preset IDs must be unique")
        XCTAssertTrue(PresetCatalog.food.allSatisfy { $0.category == .food })
        XCTAssertTrue(PresetCatalog.gear.allSatisfy { $0.category == .gear })
    }

    func testUnopenedPresetMakesUnopenedItem() throws {
        let sauce = try XCTUnwrap(PresetCatalog.preset(id: "pasta_sauce"))
        let item = sauce.makeItem()
        XCTAssertTrue(item.isUnopened)
        XCTAssertNil(item.openedLifespanDays)
        XCTAssertNil(try item.lifecycleRecord().kind)
        XCTAssertEqual(item.status, .active)
    }

    // MARK: Sample Fridge

    @MainActor
    func testSampleFridgeSeedsOnceAndClears() throws {
        let container = SharedModelContainer.inMemory()
        let context = container.mainContext
        let suite = "LifeBarTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        try SampleFridgeSeeder.seedIfNeeded(in: context, defaults: defaults)
        try SampleFridgeSeeder.seedIfNeeded(in: context, defaults: defaults) // idempotent

        let items = try context.fetch(FetchDescriptor<TrackedItem>())
        XCTAssertEqual(items.count, 4)
        XCTAssertTrue(defaults.bool(forKey: DefaultsKey.isExploringSampleFridge))

        let spinach = try XCTUnwrap(items.first { $0.name == "Organic Spinach" })
        XCTAssertNil(spinach.hpPercentage)
        XCTAssertNotNil(try spinach.assessment().deadlineRange)

        try SampleFridgeSeeder.clearSamples(in: context, defaults: defaults)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<TrackedItem>()), 0)
        XCTAssertFalse(defaults.bool(forKey: DefaultsKey.isExploringSampleFridge))
    }
    @MainActor
    func testSeedingDoesNotOverwriteRealDataAndClearingPreservesIt() throws {
        let container = SharedModelContainer.inMemory()
        let context = container.mainContext
        let suite = "LifeBarTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let real = TrackedItem(name: "My Milk", category: .food, icon: "milk", lifespanDays: 7)
        context.insert(real)
        try context.save()
        try SampleFridgeSeeder.seedIfNeeded(in: context, defaults: defaults)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<TrackedItem>()), 1)
        XCTAssertFalse(defaults.bool(forKey: DefaultsKey.isExploringSampleFridge))
        try SampleFridgeSeeder.insertSamples(into: context)
        try SampleFridgeSeeder.clearSamples(in: context, defaults: defaults)
        XCTAssertEqual(try context.fetch(FetchDescriptor<TrackedItem>()).map(\.id), [real.id])
    }

}
