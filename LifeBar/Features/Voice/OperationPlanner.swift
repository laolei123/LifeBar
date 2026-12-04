import Foundation

struct PendingOperation: Codable, Identifiable, Sendable {
    var id = UUID()
    var operation: OperationDTO
    var reviewItem: ReviewItem?
    var applied = false
    var message: String?
    init(operation: OperationDTO, timezone: String) {
        self.operation = operation
        if let item = operation.item { reviewItem = ReviewItem(source: item, timezone: timezone) }
    }
}
@MainActor
enum OperationPlanner {
    static func requiresReview(_ pending: PendingOperation, rootRequiresConfirmation: Bool, inventory: [ItemSnapshot]) -> Bool {
        let op = pending.operation
        if rootRequiresConfirmation || op.requiresConfirmation { return true }
        if op.operation == .Add { return op.item?.needsReview != false || op.item?.uncertainFields.isEmpty != true || op.item?.dateSource != WorkerDateSource.none || pending.reviewItem?.isValid != true }
        if op.operation == .Query { return false }
        guard let id = op.targetId, let target = inventory.first(where: { $0.id == id && $0.status == .active }),
              let name = op.targetName,
              inventory.filter({ $0.status == .active && $0.name.caseInsensitiveCompare(name) == .orderedSame }).count == 1,
              target.name.caseInsensitiveCompare(name) == .orderedSame else { return true }
        // Never auto-apply a destructive mutation, including a malicious server plan.
        return op.operation == .Consume || op.operation == .Discard || op.operation == .Reset
    }
    static func apply(_ pending: PendingOperation, inventory: InventoryViewModel, rootRequiresConfirmation: Bool = false, confirmed: Bool = false) -> Bool {
        if inventory.hasAIRequest(pending.id) { return true }
        guard confirmed || !requiresReview(pending, rootRequiresConfirmation: rootRequiresConfirmation, inventory: inventory.items) else {
            inventory.errorMessage = "Confirm this operation before applying it."; return false
        }
        let op = pending.operation
        if op.operation == .Add {
            guard let row = pending.reviewItem else { return false }
            do { return inventory.performAI(.add(try row.snapshot()), requestID: pending.id, message: "Item added") }
            catch { inventory.errorMessage = error.localizedDescription; return false }
        }
        if op.operation == .Query { return inventory.performAI(.query, requestID: pending.id, message: "Inventory checked") }
        guard let id = op.targetId, let target = inventory.items.first(where: { $0.id == id && (op.operation == .Reset || $0.status == .active) }) else {
            inventory.errorMessage = "Select an active batch before applying this operation."; return false
        }
        switch op.operation {
        case .Consume: return inventory.performAI(.consume(id, quantity: op.quantity), requestID: pending.id, message: "Quantity consumed")
        case .Discard: return inventory.performAI(.discard(id, quantity: op.quantity), requestID: pending.id, message: "Quantity discarded")
        case .Reset:
            guard op.quantity == nil || op.quantity == target.quantity else { inventory.errorMessage = "Reset affects the whole batch. Split a batch first for a partial reset."; return false }
            guard target.lifeBarType == .cycle else { inventory.errorMessage = "Reset applies only to cycle items."; return false }
            return inventory.performAI(.reset(id), requestID: pending.id, message: "Cycle reset")
        case .Update:
            guard op.quantity == nil || op.quantity == target.quantity else { inventory.errorMessage = "A partial move/update needs a separate batch. Edit the command or split the batch first."; return false }
            guard let change = op.changes else { return false }
            return inventory.patchAI(id: id, patch: .init(name: change.name, quantity: change.quantity,
                location: change.storageLocation, frozen: change.isFrozen), requestID: pending.id)
        case .Add, .Query: return false
        }
    }
}
