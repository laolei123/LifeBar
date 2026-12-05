import XCTest
import SwiftData
@testable import LifeBar

@MainActor
final class ItemOperationsTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func sample(_ category: ItemCategory = .food) -> ItemSnapshot {
        ItemSnapshot(TrackedItem(name: "Sample", category: category, icon: "food",
                                 lifeBarType: category == .gear ? .cycle : .expiry, lifespanDays: 10, start: now))
    }

    private func read(_ container: ModelContainer) throws -> [ItemSnapshot] {
        try ModelContext(container).fetch(FetchDescriptor<TrackedItem>()).map(ItemSnapshot.init)
    }

    func testAddUpdateQueryAndUndoInReverseOrder() throws {
        let container = SharedModelContainer.inMemory()
        let service = ItemOperations(container: container)
        let original = sample()
        try service.execute(.add(original), at: now)
        var edited = original
        edited.name = "Edited"
        edited.photoData = Data([1, 2, 3])
        try service.execute(.update(edited), at: now)
        let queried = try service.execute(.query)
        XCTAssertEqual(queried.first?.name, edited.name)
        XCTAssertNil(queried.first?.photoData)
        XCTAssertEqual(queried.first?.imageAssetID, ItemImageAsset.key(for: Data([1, 2, 3])))
        // Query does not occupy Undo. The next Undo reverses the update.
        XCTAssertTrue(try service.undo())
        XCTAssertEqual(try read(container), [original])
        XCTAssertTrue(try service.undo())
        XCTAssertTrue(try read(container).isEmpty)
        XCTAssertFalse(try service.undo())
    }

    func testConsumeDiscardAndDurableUndo() throws {
        for discard in [false, true] {
            let container = SharedModelContainer.inMemory()
            let service = ItemOperations(container: container)
            let original = sample()
            try service.execute(.add(original))
            try service.execute(discard ? .discard(original.id) : .consume(original.id), at: now)
            let resolved = try XCTUnwrap(read(container).first)
            XCTAssertEqual(resolved.statusRaw, discard ? "discarded" : "consumed")
            XCTAssertEqual(resolved.resolvedAt, now)
            XCTAssertThrowsError(try service.execute(.consume(original.id)))
            // A fresh service/context must load Undo from the persisted log.
            XCTAssertTrue(try ItemOperations(container: container).undo())
            XCTAssertEqual(try read(container), [original])
        }
    }

    func testResetRestoresCycleAndUndoRestoresResolvedState() throws {
        let container = SharedModelContainer.inMemory()
        let service = ItemOperations(container: container)
        let original = sample(.gear)
        try service.execute(.add(original))
        try service.execute(.consume(original.id), at: now)
        let resolved = try read(container)
        let resetDate = now.addingDays(20)
        try service.execute(.reset(original.id), at: resetDate)
        let reset = try XCTUnwrap(read(container).first)
        XCTAssertEqual(reset.createdAt, original.createdAt)
        XCTAssertEqual(reset.expiryDate, resetDate.addingDays(10))
        XCTAssertEqual(reset.statusRaw, "active")
        XCTAssertNil(reset.resolvedAt)
        XCTAssertTrue(try service.undo())
        XCTAssertEqual(try read(container), resolved)
    }

    func testInvalidOperationsDoNotPersistItemsOrLogs() throws {
        let container = SharedModelContainer.inMemory()
        let service = ItemOperations(container: container)
        var invalid = sample()
        invalid.name = " "
        XCTAssertThrowsError(try service.execute(.add(invalid)))
        XCTAssertTrue(try read(container).isEmpty)
        XCTAssertEqual(try ModelContext(container).fetchCount(FetchDescriptor<OperationLog>()), 0)
        let original = sample()
        try service.execute(.add(original))
        XCTAssertThrowsError(try service.execute(.add(original)))
        XCTAssertThrowsError(try service.execute(.reset(original.id)))
        XCTAssertThrowsError(try service.execute(.discard(UUID())))
        invalid = original
        invalid.expiryDate = original.createdAt
        XCTAssertThrowsError(try service.execute(.update(invalid)))
        XCTAssertEqual(try read(container), [original])
        XCTAssertEqual(try ModelContext(container).fetchCount(FetchDescriptor<OperationLog>()), 1)
    }

    func testFreezeThawPreservesOriginalDateAndUndo() throws {
        let container = SharedModelContainer.inMemory()
        let service = ItemOperations(container: container)
        let original = sample()
        try service.execute(.add(original))
        let freezeDate = now.addingDays(5)
        try service.setFrozen(true, id: original.id, at: freezeDate)
        try service.setFrozen(true, id: original.id, at: now.addingDays(6)) // idempotent
        let frozen = try XCTUnwrap(read(container).first)
        XCTAssertNil(frozen.makeItem().hpPercentage(at: now.addingDays(100)))
        try service.setFrozen(false, id: original.id, at: now.addingDays(45))
        let thawed = try XCTUnwrap(read(container).first)
        XCTAssertEqual(thawed.expiryDate, original.expiryDate)
        XCTAssertNil(thawed.makeItem().hpPercentage(at: now.addingDays(45)))
        XCTAssertTrue(try service.undo())
        XCTAssertEqual(try read(container), [frozen])
        XCTAssertTrue(try service.undo())
        XCTAssertEqual(try read(container), [original])
    }

    func testOpeningCapsExpiryAndIsUndoable() throws {
        let container = SharedModelContainer.inMemory()
        let service = ItemOperations(container: container)
        var original = sample()
        original.isUnopened = true
        original.openedLifespanDays = 5
        try service.execute(.add(original))
        try service.open(id: original.id, at: now.addingDays(9))
        let opened = try XCTUnwrap(read(container).first)
        XCTAssertFalse(opened.isUnopened)
        XCTAssertEqual(opened.expiryDate, original.expiryDate)
        XCTAssertEqual(opened.createdAt, original.createdAt)
        XCTAssertNotNil(try opened.makeItem().lifecycleRecord().openedAt)
        XCTAssertThrowsError(try service.open(id: original.id))
        XCTAssertTrue(try service.undo())
        XCTAssertEqual(try read(container), [original])
        try service.open(id: original.id, at: now.addingDays(1))
        XCTAssertEqual(try read(container).first?.expiryDate, original.expiryDate)
    }

    func testStorageTransitionsRejectInvalidOrderingAndOpeningFrozenItems() throws {
        let container = SharedModelContainer.inMemory()
        let service = ItemOperations(container: container)
        var original = sample()
        original.isUnopened = true
        original.openedLifespanDays = 5
        try service.execute(.add(original))
        // Recording actual opening/freezing remains possible after a legacy date; it cannot claim safety.
        try service.open(id: original.id, at: now.addingDays(11))
        XCTAssertTrue(try service.undo())
        try service.setFrozen(true, id: original.id, at: now.addingDays(1))
        XCTAssertThrowsError(try service.open(id: original.id, at: now.addingDays(2)))
        XCTAssertThrowsError(try service.setFrozen(false, id: original.id, at: now))
    }

    func testExpiryDoesNotResolveOrDeleteItem() throws {
        let container = SharedModelContainer.inMemory()
        let service = ItemOperations(container: container)
        let original = sample()
        try service.execute(.add(original))
        let queried = try service.execute(.query, at: now.addingDays(100))
        XCTAssertEqual(queried, [original])
        XCTAssertEqual(queried.first?.makeItem().hpPercentage(at: now.addingDays(100)), 0)
        XCTAssertEqual(queried.first?.statusRaw, "active")
    }

    func testUndoConflictDoesNotOverwriteExternalChange() throws {
        let container = SharedModelContainer.inMemory()
        let original = sample()
        try ItemOperations(container: container).execute(.add(original))
        let external = ModelContext(container)
        let item = try XCTUnwrap(external.fetch(FetchDescriptor<TrackedItem>()).first)
        item.name = "External edit"
        try external.save()
        XCTAssertThrowsError(try ItemOperations(container: container).undo())
        XCTAssertEqual(try read(container).first?.name, "External edit")
    }
}
