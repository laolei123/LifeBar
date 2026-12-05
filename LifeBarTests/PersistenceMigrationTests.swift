import XCTest
import SwiftData
@testable import LifeBar

/// Exact persisted Phase 1 field inventory, frozen as a migration fixture. Do not modernize these types.
private enum PhaseOneFixture: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [TrackedItem.self, OperationLog.self] }
    @Model final class TrackedItem {
        @Attribute(.unique) var id: UUID = UUID()
        var lifeBarTypeRaw: String = "expiry"
        var name: String = ""
        var categoryRaw: String = "food"
        var icon: String = "food"
        var createdAt: Date = Date.now
        var expiryDate: Date = Date.now
        var cycleDays: Int = 1
        var estimatedPrice: Double = 0
        var statusRaw: String = "active"
        var isFrozen: Bool = false
        var frozenAt: Date?
        var isUnopened: Bool = false
        var openedLifespanDays: Int?
        @Attribute(.externalStorage) var photoData: Data?
        var resolvedAt: Date?
        var isSample: Bool = false
        init(id: UUID, name: String, start: Date) {
            self.id = id; self.name = name; createdAt = start
            expiryDate = start.addingTimeInterval(10 * 86_400)
            cycleDays = 10
        }
    }
    @Model final class OperationLog {
        @Attribute(.unique) var id: UUID
        var kind: String
        var itemID: UUID?
        var timestamp: Date
        var before: Data?
        var after: Data?
        var undone: Bool
        var sequence: Int
        init(itemID: UUID, after: Data, timestamp: Date) {
            id = UUID(); kind = "Add"; self.itemID = itemID
            self.after = after; self.timestamp = timestamp; undone = false; sequence = 1
        }
    }
}

@MainActor
final class PersistenceMigrationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private func temporaryStore() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("LifeBar.store")
    }
    private func open(_ url: URL) throws -> ModelContainer {
        let schema = SharedModelContainer.schema
        return try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
    }
    private func remove(_ url: URL) {
        do { try FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        catch { XCTFail("Could not remove fixture: \(error)") }
    }
    func testContentMigrationIsIdempotentAndPreservesOriginalDatesAndIDs() throws {
        let container = SharedModelContainer.inMemory(), context = container.mainContext
        let legacy = TrackedItem(name: "Milk", category: .food, icon: "milk", lifespanDays: 10, start: now)
        let id = legacy.id, date = legacy.expiryDate
        context.insert(legacy); try context.save()
        try Phase15Migration.migrate(container: container)
        try Phase15Migration.migrate(container: container)
        let read = ModelContext(container)
        let item = try XCTUnwrap(read.fetch(FetchDescriptor<TrackedItem>()).first)
        XCTAssertEqual(item.id, id); XCTAssertEqual(item.expiryDate, date)
        let record = try item.lifecycleRecord()
        XCTAssertEqual(record.dates.first?.timestamp, date)
        XCTAssertEqual(record.dates.first?.evidence.verification, .needsConfirmation)
        XCTAssertEqual(try read.fetchCount(FetchDescriptor<TrackedItem>()), 1)
    }
    func testLegacyLogDecoderAndUndoSurviveContentMigration() throws {
        let container = SharedModelContainer.inMemory(), context = container.mainContext
        let item = TrackedItem(name: "Milk", category: .food, icon: "milk", lifespanDays: 10, start: now)
        let bytes = Data([1, 2, 3]); item.photoData = bytes
        let snapshot = ItemSnapshot(item)
        context.insert(item)
        context.insert(OperationLog(kind: "Add", itemID: item.id, timestamp: now, before: nil, after: try JSONEncoder().encode(snapshot), sequence: 1))
        // A legacy Query must never mask the last real modification.
        context.insert(OperationLog(kind: "Query", itemID: nil, timestamp: now, before: nil, after: nil, sequence: 2))
        try context.save()
        try Phase15Migration.migrate(container: container)
        XCTAssertTrue(try ItemOperations(container: container).undo())
        XCTAssertEqual(try ModelContext(container).fetchCount(FetchDescriptor<TrackedItem>()), 0)
        XCTAssertEqual(try ModelContext(container).fetchCount(FetchDescriptor<ItemImageAsset>()), 1)
    }
    func testFrozenLegacyLogSurvivesContentMigration() throws {
        let container = SharedModelContainer.inMemory(), context = container.mainContext
        let item = TrackedItem(name: "Frozen", category: .food, icon: "food", lifespanDays: 10, start: now)
        item.isFrozen = true; item.frozenAt = now
        context.insert(item)
        context.insert(OperationLog(kind: "Add", itemID: item.id, timestamp: now, before: nil, after: try JSONEncoder().encode(ItemSnapshot(item)), sequence: 1))
        try context.save(); try Phase15Migration.migrate(container: container)
        XCTAssertTrue(try ItemOperations(container: container).undo())
    }
    func testDiskPersistenceAndUndoAcrossContainerReopen() throws {
        let url = try temporaryStore(); defer { remove(url) }
        let id = UUID()
        do {
            let container = try open(url)
            let item = TrackedItem(id: id, name: "Cat food", createdAt: now, photoData: Data([42, 43, 44]))
            try ItemOperations(container: container).execute(.add(ItemSnapshot(item)), at: now)
        }
        do {
            let container = try open(url), context = ModelContext(container)
            XCTAssertEqual(try context.fetch(FetchDescriptor<TrackedItem>()).first?.id, id)
            XCTAssertEqual(try context.fetch(FetchDescriptor<ItemImageAsset>()).first?.bytes, Data([42, 43, 44]))
            XCTAssertTrue(try ItemOperations(container: container).undo())
        }
        do {
            let container = try open(url)
            XCTAssertEqual(try ModelContext(container).fetchCount(FetchDescriptor<TrackedItem>()), 0)
        }
    }
    func testPhaseOneDiskSchemaUpgradePreservesRecordsAndUndo() throws {
        let url = try temporaryStore(); defer { remove(url) }
        let id = UUID()
        let snapshot = ItemSnapshot(TrackedItem(id: id, name: "Old milk", category: .food, icon: "food", createdAt: now, expiryDate: now.addingDays(10), cycleDays: 10))
        do {
            let schema = Schema(PhaseOneFixture.models)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
            let context = ModelContext(container)
            context.insert(PhaseOneFixture.TrackedItem(id: id, name: "Old milk", start: now))
            context.insert(PhaseOneFixture.OperationLog(itemID: id, after: try JSONEncoder().encode(snapshot), timestamp: now))
            try context.save()
        }
        do {
            let container = try open(url)
            try Phase15Migration.migrate(container: container)
            let context = ModelContext(container), item = try XCTUnwrap(context.fetch(FetchDescriptor<TrackedItem>()).first)
            XCTAssertEqual(item.id, id)
            XCTAssertEqual(item.expiryDate, snapshot.expiryDate)
            XCTAssertEqual(try item.lifecycleRecord().dates.first?.evidence.source, .legacy)
            XCTAssertTrue(try ItemOperations(container: container).undo())
        }
    }
    func testMigrationFailureDoesNotDeleteLegacyRecord() throws {
        let container = SharedModelContainer.inMemory(), context = container.mainContext
        let item = TrackedItem(name: "Legacy", category: .food, icon: "food", lifespanDays: 10, start: now)
        item.lifeBarType = .cycle; item.cycleDays = -1
        context.insert(item); try context.save()
        XCTAssertThrowsError(try Phase15Migration.migrate(container: container))
        let restored = try XCTUnwrap(ModelContext(container).fetch(FetchDescriptor<TrackedItem>()).first)
        XCTAssertEqual(restored.id, item.id)
        XCTAssertNil(restored.lifecycleData)
    }
    func testLargeInventoryCalculationPerformance() throws {
        let records = (0..<10_000).map { index -> LifecycleRecord in
            var value = LifecycleRecord(kind: .usage)
            value.usage.accumulated = Sourced(value: Double(index), evidence: Evidence(source: .user, verification: .estimated))
            value.usage.referenceLimit = Sourced(value: 20_000, evidence: Evidence(source: .manufacturer, verification: .estimated))
            return value
        }
        measure {
            let assessments = records.map { LegacyQuantityEngine.evaluate($0, createdAt: now, at: now) }
            XCTAssertEqual(assessments.count, 10_000)
        }
    }
}
