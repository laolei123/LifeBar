import XCTest
import SwiftData
@testable import LifeBar

/// Written for the host app/Xcode. Linux does not execute JavaScriptCore or SwiftData.
@MainActor
final class HouseholdVoiceTests: XCTestCase {
    func testShoppingPlanDoesNotInventInventory() throws {
        let container = SharedModelContainer.inMemory()
        let operations = ItemOperations(container: container)
        _ = try operations.executeHousehold(text: "add two cartons of juice", requestID: UUID())
        XCTAssertEqual(try operations.execute(.query).count, 0)
        let context = ModelContext(container)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<HouseholdWorkspace>()), 1)
    }
    func testPurchaseReplayAndUndoUseCommonHistory() throws {
        let container = SharedModelContainer.inMemory()
        let operations = ItemOperations(container: container)
        let id = UUID()
        _ = try operations.executeHousehold(text: "bought milk", requestID: id)
        XCTAssertEqual(try operations.execute(.query).count, 1)
        _ = try operations.executeHousehold(text: "bought milk", requestID: id)
        XCTAssertEqual(try operations.execute(.query).count, 1)
        XCTAssertTrue(try operations.undo())
        XCTAssertEqual(try operations.execute(.query).count, 0)
        _ = try operations.executeHousehold(text: "bought milk", requestID: id)
        XCTAssertEqual(try operations.execute(.query).count, 0)
        XCTAssertTrue(try operations.hasApplied(id))
    }
    func testReadOnlyAndClarificationLeaveNoHistoryOrWorkspace() throws {
        let container = SharedModelContainer.inMemory()
        let operations = ItemOperations(container: container)
        _ = try operations.executeHousehold(text: "delete all inventory", requestID: UUID())
        _ = try operations.executeHousehold(text: "do we have milk", requestID: UUID())
        let context = ModelContext(container)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<OperationLog>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<HouseholdWorkspace>()), 0)
    }
    func testManualChangesConflictWithOlderVoiceUndo() throws {
        let container = SharedModelContainer.inMemory()
        let operations = ItemOperations(container: container)
        _ = try operations.executeHousehold(text: "bought bread", requestID: UUID())
        let snapshot = try XCTUnwrap(operations.execute(.query).first)
        var updated = snapshot
        updated.name = "Whole grain bread"
        try operations.execute(.update(updated))
        XCTAssertTrue(try operations.undo()) // manual operation, never rewinds another record silently
        XCTAssertTrue(try operations.undo()) // voice purchase now has its exact after-state again
        XCTAssertEqual(try operations.execute(.query).count, 0)
    }
    func testHouseholdMetadataIncludedInEverySnapshot() throws {
        let item = TrackedItem(name: "Coffee")
        item.householdData = Data("{\"quantity\":null}".utf8)
        let snapshot = ItemSnapshot(item)
        let restored = try JSONDecoder().decode(ItemSnapshot.self, from: JSONEncoder().encode(snapshot)).makeItem()
        XCTAssertEqual(restored.id, item.id)
        XCTAssertEqual(restored.householdData, item.householdData)
    }
}
