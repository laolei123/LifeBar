import XCTest
import SwiftData
@testable import LifeBar

@MainActor
final class UniversalOperationsTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private var evidence: Evidence { Evidence(source: .user, verification: .estimated) }
    private func consumption(name: String = "Cat food") throws -> ItemSnapshot {
        let item = TrackedItem(name: name, category: .pets, lifeBarType: .consumption, createdAt: now)
        var record = try item.lifecycleRecord()
        record.consumption.initial = Sourced(value: 100, evidence: evidence)
        record.consumption.remaining = Sourced(value: ValueRange(lower: 100, upper: 100), evidence: evidence)
        record.consumption.lastCalibration = now
        record.consumption.periodStartedAt = now
        record.consumption.unit = "g"
        try item.setLifecycleRecord(record)
        return ItemSnapshot(item)
    }
    private func read(_ container: ModelContainer) throws -> [ItemSnapshot] {
        try ModelContext(container).fetch(FetchDescriptor<TrackedItem>()).map(ItemSnapshot.init)
    }
    func testBatchCreationAndSingleDurableUndo() throws {
        let container = SharedModelContainer.inMemory()
        let first = ItemSnapshot(TrackedItem(name: "Milk", createdAt: now))
        let second = try consumption()
        try ItemOperations(container: container).executeBatch([.add(first), .add(second)], at: now)
        XCTAssertEqual(try read(container).count, 2)
        XCTAssertEqual(try ModelContext(container).fetchCount(FetchDescriptor<OperationLog>()), 1)
        XCTAssertTrue(try ItemOperations(container: container).undo())
        XCTAssertTrue(try read(container).isEmpty)
    }
    func testBatchUpdatesAndMixedOperationsUndoTogether() throws {
        let container = SharedModelContainer.inMemory(), first = try consumption(), second = try consumption(name: "Shampoo")
        let service = ItemOperations(container: container)
        try service.executeBatch([.add(first), .add(second)], at: now)
        try service.executeBatch([.partialConsume(first.id, 20), .consume(second.id)], at: now.addingDays(5))
        XCTAssertTrue(try service.undo())
        XCTAssertEqual(Set(try read(container).map(\.id)), Set([first.id, second.id]))
        XCTAssertEqual(try read(container).first(where: { $0.id == first.id }), first)
        XCTAssertEqual(try read(container).first(where: { $0.id == second.id }), second)
    }
    func testBatchRollbackLeavesItemsLogsAndEventsUnchanged() throws {
        let container = SharedModelContainer.inMemory()
        let original = try consumption()
        let writer = ItemOperations(container: container)
        try writer.execute(.add(original), at: now)
        XCTAssertThrowsError(try writer.executeBatch([.partialConsume(original.id, 20), .discard(UUID())], at: now.addingDays(1)))
        XCTAssertEqual(try read(container), [original])
        let context = ModelContext(container)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<OperationLog>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<LifecycleHistoryEvent>()), 0)
    }
    func testPartialConsumptionAndCalibrationAreUndoable() throws {
        let container = SharedModelContainer.inMemory(), original = try consumption()
        let service = ItemOperations(container: container)
        try service.execute(.add(original), at: now)
        try service.execute(.partialConsume(original.id, 20), at: now)
        var record = try XCTUnwrap(read(container).first).makeItem().lifecycleRecord()
        XCTAssertEqual(record.consumption.remaining?.value.lower, 80)
        let quantity = Sourced(value: ValueRange(lower: 40, upper: 60), evidence: evidence)
        try service.execute(.calibrate(original.id, quantity), at: now.addingDays(10))
        record = try XCTUnwrap(read(container).first).makeItem().lifecycleRecord()
        XCTAssertEqual(record.consumption.lastCalibration, now.addingDays(10))
        XCTAssertNotNil(record.consumption.ratePerDay)
        XCTAssertEqual(record.consumption.remaining?.value, quantity.value)
        XCTAssertTrue(try service.undo())
        XCTAssertTrue(try service.undo())
        XCTAssertEqual(try read(container), [original])
    }
    func testPartialUseDoesNotTreatOldObservationAsCurrentMeasurement() throws {
        let container = SharedModelContainer.inMemory(), original = try consumption(), service = ItemOperations(container: container)
        try service.execute(.add(original), at: now)
        try service.execute(.partialConsume(original.id, 20), at: now.addingDays(30))
        let record = try XCTUnwrap(read(container).first).makeItem().lifecycleRecord()
        XCTAssertEqual(record.consumption.remaining?.value, ValueRange(lower: 0, upper: 80))
        XCTAssertEqual(record.consumption.remaining?.evidence.verification, .estimated)
        XCTAssertNil(record.consumption.measured)
    }
    func testCannotConsumeNegativeOrMoreThanKnownLowerQuantity() throws {
        let container = SharedModelContainer.inMemory(), original = try consumption()
        let service = ItemOperations(container: container)
        try service.execute(.add(original), at: now)
        for value in [-1.0, 0, 101, .nan, .infinity] {
            XCTAssertThrowsError(try service.execute(.partialConsume(original.id, value), at: now))
        }
        XCTAssertEqual(try read(container), [original])
    }
    func testCompletionLearningAndReplenishmentPreserveIdentity() throws {
        let container = SharedModelContainer.inMemory(), original = try consumption()
        let service = ItemOperations(container: container)
        try service.execute(.add(original), at: now)
        var day = 0
        for duration in [32, 35, 33] {
            day += duration
            try service.execute(.consume(original.id), at: now.addingDays(day))
            day += 1
            try service.execute(.replenish(original.id, nil), at: now.addingDays(day))
        }
        let item = try XCTUnwrap(read(container).first)
        let record = try item.makeItem().lifecycleRecord()
        XCTAssertEqual(item.id, original.id)
        XCTAssertEqual(item.statusRaw, "active")
        XCTAssertEqual(record.consumption.completedPeriodsDays, [32, 35, 33])
        XCTAssertEqual(record.consumption.ratePerDay?.evidence.source, .historical)
        XCTAssertEqual(record.consumption.ratePerDay?.evidence.verification, .estimated)
    }
    func testPredictionResetRetainsAuditableHistory() throws {
        let container = SharedModelContainer.inMemory(), original = try consumption()
        let service = ItemOperations(container: container)
        try service.execute(.add(original), at: now)
        try service.execute(.consume(original.id), at: now.addingDays(32))
        try service.execute(.replenish(original.id, nil), at: now.addingDays(33))
        try service.execute(.resetPrediction(original.id), at: now.addingDays(34))
        XCTAssertTrue(try XCTUnwrap(read(container).first).makeItem().lifecycleRecord().consumption.completedPeriodsDays.isEmpty)
        let count = try ModelContext(container).fetchCount(FetchDescriptor<LifecycleHistoryEvent>())
        XCTAssertEqual(count, 3)
        XCTAssertTrue(try service.undo())
        XCTAssertEqual(try XCTUnwrap(read(container).first).makeItem().lifecycleRecord().consumption.completedPeriodsDays, [32])
    }
    func testUsageAccumulationAndUndo() throws {
        let item = TrackedItem(name: "Shoes", category: .fitness, lifeBarType: .usage, createdAt: now)
        var record = try item.lifecycleRecord(); record.usage.unit = "km"
        try item.setLifecycleRecord(record)
        let original = ItemSnapshot(item), container = SharedModelContainer.inMemory()
        let service = ItemOperations(container: container)
        try service.execute(.add(original), at: now)
        try service.execute(.accumulateUsage(original.id, 8), at: now)
        XCTAssertEqual(try XCTUnwrap(read(container).first).makeItem().lifecycleRecord().usage.accumulated?.value, 8)
        XCTAssertTrue(try service.undo())
        XCTAssertEqual(try read(container), [original])
    }
    func testRepeatedPurchasesRemainSeparateBatches() throws {
        let container = SharedModelContainer.inMemory(), a = try consumption(), b = try consumption()
        try ItemOperations(container: container).executeBatch([.add(a), .add(b)], at: now)
        let duplicates = try DuplicateDetection.candidates(for: a, inventory: read(container))
        XCTAssertEqual(duplicates.map(\.itemID), [b.id])
        XCTAssertEqual(try read(container).count, 2)
    }
    func testExplicitCompatibleMergeAndUndoRestoreBothIDs() throws {
        let container = SharedModelContainer.inMemory(), a = try consumption(), b = try consumption()
        let service = ItemOperations(container: container)
        try service.executeBatch([.add(a), .add(b)], at: now)
        XCTAssertThrowsError(try service.execute(.merge(target: a.id, source: b.id, confirmed: false), at: now))
        try service.execute(.merge(target: a.id, source: b.id, confirmed: true), at: now)
        XCTAssertEqual(try read(container).count, 1)
        XCTAssertEqual(try XCTUnwrap(read(container).first).makeItem().lifecycleRecord().consumption.initial?.value, 200)
        XCTAssertTrue(try service.undo())
        XCTAssertEqual(Set(try read(container).map(\.id)), Set([a.id, b.id]))
    }
    func testDifferentExpiryBatchesCannotMerge() throws {
        let container = SharedModelContainer.inMemory(), a = try consumption()
        let item = try consumption().makeItem()
        var record = try item.lifecycleRecord()
        record.dates = [LifecycleDate(label: .expiration, timestamp: now.addingDays(10), evidence: evidence)]
        try item.setLifecycleRecord(record)
        let b = ItemSnapshot(item), service = ItemOperations(container: container)
        try service.executeBatch([.add(a), .add(b)], at: now)
        XCTAssertThrowsError(try service.execute(.merge(target: a.id, source: b.id, confirmed: true), at: now))
        XCTAssertEqual(try read(container).count, 2)
    }
    func testStorageChangePersistsTypedHistoryAndUndoRestoresState() throws {
        let container = SharedModelContainer.inMemory(), item = try consumption()
        let writer = ItemOperations(container: container)
        try writer.execute(.add(item), at: now)
        let state = StorageState(location: "Pantry", condition: .roomTemperature, evidence: evidence)
        try writer.execute(.storage(item.id, state), at: now)
        let record = try XCTUnwrap(read(container).first).makeItem().lifecycleRecord()
        XCTAssertEqual(record.storage, state)
        let context = ModelContext(container)
        let history = try XCTUnwrap(context.fetch(FetchDescriptor<LifecycleHistoryEvent>()).first)
        XCTAssertEqual(try JSONDecoder().decode(LifecycleEvent.self, from: history.data).storage, state)
        XCTAssertTrue(try writer.undo())
        XCTAssertEqual(try read(container), [item])
        XCTAssertTrue(try XCTUnwrap(ModelContext(container).fetch(FetchDescriptor<LifecycleHistoryEvent>()).first).reversed)
    }
    func testOriginalPrintedDateSurvivesOpenFreezeThawStorageAndUndo() throws {
        let item = TrackedItem(name: "Sauce", lifeBarType: .expiry, createdAt: now, isUnopened: true)
        var record = try item.lifecycleRecord()
        record.dates = [LifecycleDate(label: .useBy, timestamp: now.addingDays(20), evidence:
            Evidence(source: .printedProduct, verification: .verified, observedText: "Use by", userConfirmed: true))]
        try item.setLifecycleRecord(record)
        let original = ItemSnapshot(item), container = SharedModelContainer.inMemory()
        let writer = ItemOperations(container: container)
        try writer.execute(.add(original), at: now)
        try writer.executeBatch([.open(item.id), .freeze(item.id, true)], at: now.addingDays(1))
        try writer.execute(.freeze(item.id, false), at: now.addingDays(40))
        XCTAssertEqual(try XCTUnwrap(read(container).first).makeItem().lifecycleRecord().dates, record.dates)
        XCTAssertTrue(try writer.undo()); XCTAssertTrue(try writer.undo())
        XCTAssertEqual(try read(container), [original])
    }
    func testReadOnlyQueriesLeaveLogCountAndUndoUnchanged() throws {
        let container = SharedModelContainer.inMemory()
        let writer = ItemOperations(container: container), original = try consumption()
        try writer.execute(.add(original), at: now)
        for _ in 0..<10 { try writer.execute(.query) }
        XCTAssertEqual(try ModelContext(container).fetchCount(FetchDescriptor<OperationLog>()), 1)
        XCTAssertTrue(try writer.undo()); XCTAssertTrue(try read(container).isEmpty)
    }
    func testBatchUndoConflictDoesNotPartiallyRestore() throws {
        let container = SharedModelContainer.inMemory(), a = try consumption(), b = try consumption()
        try ItemOperations(container: container).executeBatch([.add(a), .add(b)], at: now)
        let external = ModelContext(container)
        let item = try XCTUnwrap(external.fetch(FetchDescriptor(predicate: TrackedItem.predicate(id: b.id))).first)
        item.name = "User correction"; try external.save()
        XCTAssertThrowsError(try ItemOperations(container: container).undo())
        XCTAssertEqual(try read(container).count, 2)
    }
    func testRequestReceiptPreventsReplayEvenAfterUndo() throws {
        let container = SharedModelContainer.inMemory()
        let service = ItemOperations(container: container), requestID = UUID(), item = try consumption()
        try service.executeBatch([.add(item)], at: now, requestID: requestID)
        XCTAssertTrue(try service.undo())
        XCTAssertTrue(try ItemOperations(container: container).hasApplied(requestID))
        XCTAssertThrowsError(try service.executeBatch([.add(item)], at: now, requestID: requestID))
        XCTAssertTrue(try read(container).isEmpty)
    }
    func testImageBytesDeduplicatedAcrossItemsAndHistory() throws {
        let container = SharedModelContainer.inMemory(), service = ItemOperations(container: container)
        let bytes = Data(repeating: 128, count: 256_000)
        let a = TrackedItem(name: "A", createdAt: now, photoData: bytes)
        let b = TrackedItem(name: "B", createdAt: now, photoData: bytes)
        try service.executeBatch([.add(ItemSnapshot(a)), .add(ItemSnapshot(b))], at: now)
        for index in 0..<20 { try service.execute(.category(a.id, .custom, "Category \(index)"), at: now) }
        let context = ModelContext(container)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ItemImageAsset>()), 1)
        let logs = try context.fetch(FetchDescriptor<OperationLog>())
        XCTAssertEqual(logs.count, 21)
        XCTAssertLessThan(logs.reduce(0) { $0 + ($1.before?.count ?? 0) + ($1.after?.count ?? 0) }, bytes.count)
        XCTAssertTrue(try service.undo())
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ItemImageAsset>()), 1)
    }
    func testLargeInventoryBatchAndQueryPreserveEveryRecord() throws {
        let container = SharedModelContainer.inMemory(), service = ItemOperations(container: container)
        let items = (0..<1_000).map { ItemSnapshot(TrackedItem(name: "Item \($0)", createdAt: now)) }
        try service.executeBatch(items.map(ItemOperations.Command.add), at: now)
        XCTAssertEqual(try service.execute(.query).count, 1_000)
        XCTAssertTrue(try service.undo())
        XCTAssertTrue(try read(container).isEmpty)
    }
}

@MainActor
final class ProgressiveInformationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private func read(_ container: ModelContainer) throws -> TrackedItem {
        try XCTUnwrap(ModelContext(container).fetch(FetchDescriptor<TrackedItem>()).first)
    }
    func testUnknownItemCanBeOpenedWithoutAForm() throws {
        let container = SharedModelContainer.inMemory(), service = ItemOperations(container: container)
        let item = TrackedItem(name: "Sauce", createdAt: now)
        try service.execute(.add(ItemSnapshot(item)), at: now)
        try service.open(id: item.id, at: now.addingDays(1))
        let record = try read(container).lifecycleRecord()
        XCTAssertEqual(record.openedAt?.value, now.addingDays(1))
        XCTAssertTrue(record.dates.isEmpty)
    }
    func testUnknownQuantityCanRecordPartialConsumptionWithoutFabrication() throws {
        let container = SharedModelContainer.inMemory(), service = ItemOperations(container: container)
        let item = TrackedItem(name: "Apples", createdAt: now)
        try service.execute(.add(ItemSnapshot(item)), at: now)
        try service.execute(.partialConsume(item.id, 2), at: now)
        let record = try read(container).lifecycleRecord()
        XCTAssertEqual(record.kind, .consumption)
        XCTAssertNil(record.consumption.remaining)
        let fact = try XCTUnwrap(ModelContext(container).fetch(FetchDescriptor<LifecycleHistoryEvent>()).first)
        XCTAssertEqual(try JSONDecoder().decode(LifecycleEvent.self, from: fact.data).quantity?.value.lower, 2)
    }
    func testCalibrationDoesNotRequireInitialQuantity() throws {
        let container = SharedModelContainer.inMemory(), service = ItemOperations(container: container)
        let item = TrackedItem(name: "Coffee", createdAt: now)
        try service.execute(.add(ItemSnapshot(item)), at: now)
        let quantity = Sourced(value: ValueRange(lower: 200, upper: 250), evidence: Evidence(source: .user, verification: .estimated))
        try service.execute(.calibrate(item.id, quantity), at: now)
        XCTAssertEqual(try read(container).lifecycleRecord().consumption.remaining?.value, quantity.value)
        XCTAssertNil(try read(container).assessment(at: now).progress)
    }
    func testCycleCompletionDoesNotRequireAnInterval() throws {
        let container = SharedModelContainer.inMemory(), service = ItemOperations(container: container)
        let item = TrackedItem(name: "Air filter", createdAt: now)
        try service.execute(.add(ItemSnapshot(item)), at: now)
        try service.execute(.reset(item.id), at: now)
        let record = try read(container).lifecycleRecord()
        XCTAssertEqual(record.recurrence.lastCompleted?.value, now)
        XCTAssertNil(record.recurrence.intervalDays)
        XCTAssertNil(try read(container).assessment(at: now).deadlineRange)
    }
    func testUnknownItemCanRecordUsageAndReplenishment() throws {
        for usage in [false, true] {
            let container = SharedModelContainer.inMemory(), service = ItemOperations(container: container)
            let item = TrackedItem(name: usage ? "Shoes" : "Cat food", createdAt: now)
            try service.execute(.add(ItemSnapshot(item)), at: now)
            try service.execute(usage ? .accumulateUsage(item.id, 8) : .replenish(item.id, nil), at: now)
            let record = try read(container).lifecycleRecord()
            XCTAssertEqual(record.kind, usage ? .usage : .consumption)
            XCTAssertNil(try read(container).assessment(at: now).progress)
        }
    }
    func testStaleFullUpdateCannotOverwriteLaterCorrection() throws {
        let container = SharedModelContainer.inMemory(), service = ItemOperations(container: container)
        let item = TrackedItem(name: "Original", createdAt: now), snapshot: ItemSnapshot
        snapshot = ItemSnapshot(item)
        try service.execute(.add(snapshot), at: now)
        try service.execute(.category(item.id, .pets, nil), at: now)
        var stale = snapshot; stale.name = "Stale edit"
        XCTAssertThrowsError(try service.execute(.update(stale), at: now))
        XCTAssertEqual(try read(container).category, .pets)
    }
    func testBatchFullUpdatesRestoreBothOriginalsWithOneUndo() throws {
        let container = SharedModelContainer.inMemory(), service = ItemOperations(container: container)
        let a = ItemSnapshot(TrackedItem(name: "A", createdAt: now)), b = ItemSnapshot(TrackedItem(name: "B", createdAt: now))
        try service.executeBatch([.add(a), .add(b)], at: now)
        var aa = a, bb = b; aa.name = "AA"; bb.name = "BB"
        try service.executeBatch([.update(aa), .update(bb)], at: now)
        XCTAssertTrue(try service.undo())
        let items = try ModelContext(container).fetch(FetchDescriptor<TrackedItem>()).map(ItemSnapshot.init)
        XCTAssertEqual(items.first(where: { $0.id == a.id }), a)
        XCTAssertEqual(items.first(where: { $0.id == b.id }), b)
    }
}
