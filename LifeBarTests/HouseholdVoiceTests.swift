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
        XCTAssertEqual(try operations.execute(.query).count, 0)
        XCTAssertEqual(try purchaseRows(container).count, 1)
        _ = try operations.executeHousehold(text: "bought milk", requestID: id)
        XCTAssertEqual(try operations.execute(.query).count, 0)
        XCTAssertEqual(try purchaseRows(container).count, 1)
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
        _ = try operations.executeHousehold(text: "", requestID: UUID(), commands: [["kind": "STOCK_SET", "product": ["name": "bread", "quantity": 1]]])
        let snapshot = try XCTUnwrap(operations.execute(.query).first)
        var updated = snapshot
        updated.name = "Whole grain bread"
        try operations.execute(.update(updated))
        XCTAssertTrue(try operations.undo()) // manual operation, never rewinds another record silently
        XCTAssertTrue(try operations.undo()) // explicit stock observation has its exact after-state again
        XCTAssertEqual(try operations.execute(.query).count, 0)
    }
    private func purchaseRows(_ container: ModelContainer) throws -> [[String: Any]] {
        let workspace = try ModelContext(container).fetch(FetchDescriptor<HouseholdWorkspace>()).first
        guard let workspace else { return [] }
        return try HouseholdVoiceRuntime.object(workspace.payload)["purchases"] as? [[String: Any]] ?? []
    }
    func testDirectPurchaseEditDeleteAndUndoDoNotCreateInventory() throws {
        let container = SharedModelContainer.inMemory()
        let operations = ItemOperations(container: container)
        _ = try operations.executeHousehold(text: "", requestID: UUID(), commands: [["kind": "PURCHASE", "product": ["name": "milk", "quantity": 2]]], expectedRevision: 0)
        let id = try XCTUnwrap(purchaseRows(container).first?["id"] as? String)
        _ = try operations.executeHousehold(text: "", requestID: UUID(), commands: [["kind": "EDIT", "targetID": id, "product": ["name": "oat milk", "quantity": NSNull()]]], expectedRevision: 1)
        XCTAssertEqual(try purchaseRows(container).first?["name"] as? String, "oat milk")
        XCTAssertTrue(try purchaseRows(container).first?["quantity"] is NSNull)
        _ = try operations.executeHousehold(text: "", requestID: UUID(), commands: [["kind": "REMOVE", "targetID": id]], expectedRevision: 2)
        XCTAssertEqual(try purchaseRows(container).count, 0)
        XCTAssertTrue(try operations.undo())
        XCTAssertEqual(try purchaseRows(container).first?["name"] as? String, "oat milk")
        XCTAssertEqual(try operations.execute(.query).count, 0)
    }
    func testStaleNativeEditorCannotOverwriteNewerChange() throws {
        let container = SharedModelContainer.inMemory()
        let operations = ItemOperations(container: container)
        _ = try operations.executeHousehold(text: "", requestID: UUID(), commands: [["kind": "ADD", "product": ["name": "eggs"]]], expectedRevision: 0)
        XCTAssertThrowsError(try operations.executeHousehold(text: "", requestID: UUID(), commands: [["kind": "ADD", "product": ["name": "bread"]]], expectedRevision: 0))
        let workspace = try XCTUnwrap(ModelContext(container).fetch(FetchDescriptor<HouseholdWorkspace>()).first)
        let state = try HouseholdVoiceRuntime.object(workspace.payload)
        let lists = try XCTUnwrap(state["lists"] as? [[String: Any]])
        XCTAssertEqual((lists[0]["items"] as? [[String: Any]])?.count, 1)
    }
    func testLegacyQuickPurchaseCreatesHistoryOnlyAndUndoesAsOneBatch() throws {
        let container = SharedModelContainer.inMemory(), operations = ItemOperations(container: container)
        let now = Date()
        let proposal = try LocalCommandParser.proposal(text: "I bought milk, bread", inventory: [], requestID: UUID(), at: now)
        XCTAssertTrue(proposal.intents.allSatisfy { $0.action == .purchase })
        let commands = try InputValidator.commands(proposal, inventory: [], at: now)
        XCTAssertTrue(try operations.executeBatch(commands, at: now, requestID: proposal.requestID).isEmpty)
        XCTAssertEqual(try purchaseRows(container).count, 2)
        XCTAssertTrue(try operations.undo())
        XCTAssertEqual(try purchaseRows(container).count, 0)
        XCTAssertTrue(try operations.hasApplied(proposal.requestID))
    }
    func testLegacyMixedPurchaseAndCompletionUseOneTransactionAndUndo() throws {
        let container = SharedModelContainer.inMemory(), operations = ItemOperations(container: container)
        let now = Date(), item = TrackedItem(name: "bread")
        try operations.execute(.add(ItemSnapshot(item)), at: now)
        let inventory = try operations.execute(.query)
        let proposal = try LocalCommandParser.proposal(text: "I bought milk, the bread is finished", inventory: inventory, requestID: UUID(), at: now)
        try operations.executeBatch(InputValidator.commands(proposal, inventory: inventory, at: now), at: now, requestID: proposal.requestID)
        XCTAssertEqual(try purchaseRows(container).count, 1)
        XCTAssertEqual(try operations.execute(.query).first?.statusRaw, "consumed")
        XCTAssertTrue(try operations.undo())
        XCTAssertEqual(try purchaseRows(container).count, 0)
        XCTAssertEqual(try operations.execute(.query).first?.statusRaw, "active")
    }
    func testHouseholdMetadataIncludedInEverySnapshot() throws {
        let item = TrackedItem(name: "Coffee")
        item.householdData = Data("{\"quantity\":null}".utf8)
        let snapshot = ItemSnapshot(item)
        let restored = try JSONDecoder().decode(ItemSnapshot.self, from: JSONEncoder().encode(snapshot)).makeItem()
        XCTAssertEqual(restored.id, item.id)
        XCTAssertEqual(restored.householdData, item.householdData)
    }
    func testCheckedRowsDoNotAlsoAppearAsPendingShopping() throws {
        let state: [String: Any] = ["revision": 2, "selectedListID": "groceries", "lists": [["id": "groceries", "name": "Groceries", "permission": "edit", "items": [
            ["id": "pending", "name": "Milk", "status": "pending"],
            ["id": "done", "name": "Bread", "status": "checked"]
        ]]], "purchases": []]
        let list = try XCTUnwrap(ShoppingListProjection.read(HouseholdVoiceRuntime.data(state)))
        XCTAssertEqual(list.rows.map(\.id), ["pending"])
        XCTAssertEqual(list.completed.map(\.id), ["done"])
        XCTAssertTrue(list.purchases.isEmpty)
    }

}
