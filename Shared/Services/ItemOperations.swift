import Foundation
import SwiftData

/// All mutations and their log entry are saved together in a dedicated context.
/// Pass value snapshots across actor boundaries, never SwiftData model objects.
@MainActor
final class ItemOperations {
    enum Failure: LocalizedError {
        case missingItem, invalidState, invalidInput, undoConflict
        var errorDescription: String? {
            switch self {
            case .missingItem: "This batch is no longer available."
            case .invalidState: "The batch's current state does not support this action."
            case .invalidInput: "Check the name, quantity, value and tracking dates. Quantity cannot exceed the remaining batch."
            case .undoConflict: "This item changed after the recorded action. Undo did not overwrite it."
            }
        }
    }
    enum Command {
        case add(ItemSnapshot)
        case update(ItemSnapshot)
        case consume(UUID, quantity: Double? = nil)
        case discard(UUID, quantity: Double? = nil)
        case reset(UUID)
        case query
    }

    private let context: ModelContext

    init(container: ModelContainer) {
        context = ModelContext(container)
        context.autosaveEnabled = false
    }

    private func find(_ id: UUID) throws -> TrackedItem {
        let items = try context.fetch(FetchDescriptor(predicate: TrackedItem.predicate(id: id)))
        guard let item = items.first else { throw Failure.missingItem }
        return item
    }

    private func validate(_ item: TrackedItem) throws {
        guard !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              item.quantity.isFinite, item.quantity > 0,
              StorageLocation(rawValue: item.storageLocationRaw) != nil,
              DateBasis(rawValue: item.dateBasisRaw) != nil,
              item.cycleDays > 0, item.estimatedPrice.isFinite, item.estimatedPrice >= 0,
              item.createdAt.timeIntervalSinceReferenceDate.isFinite,
              item.expiryDate.timeIntervalSinceReferenceDate.isFinite,
              item.expiryDate > item.createdAt,
              ItemCategory(rawValue: item.categoryRaw) != nil,
              LifeBarType(rawValue: item.lifeBarTypeRaw) != nil,
              ItemStatus(rawValue: item.statusRaw) != nil,
              item.isFrozen == (item.frozenAt != nil),
              item.frozenAt.map({ $0 >= item.createdAt && $0 < item.expiryDate }) ?? true,
              item.openedLifespanDays.map({ $0 > 0 }) ?? true,
              !item.isUnopened || item.openedLifespanDays != nil,
              (item.status == .active) == (item.resolvedAt == nil),
              item.status == .active || !item.isFrozen,
              item.resolvedAt.map({ $0.timeIntervalSinceReferenceDate.isFinite && $0 >= item.createdAt }) ?? true
        else { throw Failure.invalidInput }
    }

    private func nextSequence() throws -> Int {
        let logs = try context.fetch(FetchDescriptor<OperationLog>(sortBy: [SortDescriptor(\.sequence, order: .reverse)]))
        return (logs.first?.sequence ?? 0) + 1
    }

    /// Query is logged but read-only; Undo acknowledges it without changing items.
    @discardableResult
    func execute(_ command: Command, at now: Date = .now, requestID: UUID? = nil) throws -> [ItemSnapshot] {
        do {
            guard now.timeIntervalSinceReferenceDate.isFinite else { throw Failure.invalidInput }
            if let requestID {
                let prior = try context.fetch(FetchDescriptor<OperationLog>(predicate: #Predicate { $0.requestID == requestID }))
                if !prior.isEmpty { return try context.fetch(FetchDescriptor<TrackedItem>()).map(ItemSnapshot.init) }
            }
            var resolution: ItemSnapshot?
            var before: ItemSnapshot?
            var item: TrackedItem?
            let kind: String
            switch command {
            case .add(let snapshot):
                guard try context.fetchCount(FetchDescriptor(predicate: TrackedItem.predicate(id: snapshot.id))) == 0,
                      snapshot.statusRaw == ItemStatus.active.rawValue else { throw Failure.invalidInput }
                kind = "Add"
                let added = snapshot.makeItem()
                context.insert(added)
                item = added
            case .update(let snapshot):
                kind = "Update"
                let existing = try find(snapshot.id)
                guard existing.status == .active, snapshot.statusRaw == ItemStatus.active.rawValue else { throw Failure.invalidState }
                before = ItemSnapshot(existing)
                snapshot.apply(to: existing)
                item = existing
            case .consume(let id, let quantity), .discard(let id, let quantity):
                let existing = try find(id)
                guard existing.status == .active, now >= existing.createdAt else { throw Failure.invalidState }
                let requested = quantity ?? existing.quantity
                guard requested.isFinite, requested > 0 else { throw Failure.invalidInput }
                // Treat representational subtraction noise as the remaining whole
                // quantity (e.g. 0.3 - 0.1 followed by consume 0.2).
                let tolerance = max(existing.quantity.ulp, requested.ulp) * 4
                guard requested <= existing.quantity || requested - existing.quantity <= tolerance else { throw Failure.invalidInput }
                let amount = abs(requested - existing.quantity) <= tolerance ? existing.quantity : requested
                before = ItemSnapshot(existing)
                if case .consume = command { kind = "Consume" } else { kind = "Discard" }
                var event = ItemSnapshot(existing)
                event.quantity = amount
                event.estimatedPrice = existing.estimatedPrice * (amount / existing.quantity)
                event.statusRaw = kind == "Consume" ? ItemStatus.consumed.rawValue : ItemStatus.discarded.rawValue
                event.resolvedAt = now; event.isFrozen = false; event.frozenAt = nil
                resolution = event
                if amount < existing.quantity {
                    existing.quantity -= amount
                    existing.estimatedPrice = max(0, existing.estimatedPrice - event.estimatedPrice)
                } else { event.apply(to: existing) }
                item = existing
            case .reset(let id):
                kind = "Reset"
                let existing = try find(id)
                guard existing.lifeBarType == .cycle, now >= existing.createdAt else { throw Failure.invalidState }
                before = ItemSnapshot(existing)
                existing.createdAt = now
                existing.expiryDate = now.addingDays(existing.cycleDays)
                existing.status = .active
                existing.resolvedAt = nil
                existing.isFrozen = false
                existing.frozenAt = nil
                item = existing
            case .query:
                kind = "Query"
            }
            if let item { try validate(item) }
            let encoder = JSONEncoder()
            let after = item.map(ItemSnapshot.init)
            let log = OperationLog(kind: kind, itemID: item?.id, timestamp: now,
                                   before: try before.map { try encoder.encode($0) },
                                   after: try after.map { try encoder.encode($0) },
                                   sequence: try nextSequence(), requestID: requestID,
                                   resolution: try resolution.map { try encoder.encode($0) })
            context.insert(log)
            let result = try context.fetch(FetchDescriptor<TrackedItem>(sortBy: [SortDescriptor(\.name)]))
                .map(ItemSnapshot.init)
            try context.save()
            return result
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Undo the latest outstanding operation, including across app relaunches.
    @discardableResult
    func undo() throws -> Bool {
        do {
            let logs = try context.fetch(FetchDescriptor<OperationLog>(
                predicate: #Predicate<OperationLog> { $0.undone == false },
                sortBy: [SortDescriptor(\.sequence, order: .reverse)]))
            guard let log = logs.first else { return false }
            if let id = log.itemID {
                let current = try find(id)
                let decoder = JSONDecoder()
                guard let after = log.after,
                      ItemSnapshot(current) == (try decoder.decode(ItemSnapshot.self, from: after))
                else { throw Failure.undoConflict }
                if let data = log.before {
                    try decoder.decode(ItemSnapshot.self, from: data).apply(to: current)
                } else {
                    context.delete(current)
                }
            }
            log.undone = true
            try context.save()
            return true
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Freeze and Open are Update operations, so they use the same log/Undo path.
    func setFrozen(_ frozen: Bool, id: UUID, at now: Date = .now) throws {
        let item = try find(id)
        guard item.status == .active, item.lifeBarType == .expiry else { throw Failure.invalidState }
        guard item.isFrozen != frozen else { return }
        var snapshot = ItemSnapshot(item)
        if frozen {
            guard now >= item.createdAt, now < item.expiryDate else { throw Failure.invalidState }
            snapshot.frozenAt = now
        } else if let start = item.frozenAt {
            guard now >= start else { throw Failure.invalidInput }
            let duration = now.timeIntervalSince(start)
            snapshot.createdAt = item.createdAt.addingTimeInterval(duration)
            snapshot.expiryDate = item.expiryDate.addingTimeInterval(duration)
            snapshot.frozenAt = nil
        }
        snapshot.isFrozen = frozen
        try execute(.update(snapshot), at: now)
    }

    func open(id: UUID, at now: Date = .now) throws {
        let item = try find(id)
        guard item.status == .active, item.isUnopened, !item.isFrozen,
              let days = item.openedLifespanDays, days > 0,
              now >= item.createdAt, now < item.expiryDate else { throw Failure.invalidState }
        var snapshot = ItemSnapshot(item)
        snapshot.isUnopened = false
        snapshot.createdAt = now
        snapshot.cycleDays = days
        // Opening cannot extend the sealed expiry.
        snapshot.expiryDate = min(item.expiryDate, now.addingDays(days))
        try execute(.update(snapshot), at: now)
    }
}


extension ItemOperations {
    struct Patch: Sendable {
        var name: String?
        var quantity: Double?
        var location: StorageLocation?
        var frozen: Bool?
    }
    func applyPatch(id: UUID, patch: Patch, at now: Date = .now, requestID: UUID? = nil) throws {
        let item = try find(id)
        var value = ItemSnapshot(item)
        if let name = patch.name { value.name = name }
        if let quantity = patch.quantity { value.quantity = quantity }
        if let location = patch.location { value.storageLocationRaw = location.rawValue }
        if let frozen = patch.frozen, frozen != item.isFrozen {
            guard item.lifeBarType == .expiry, item.status == .active else { throw Failure.invalidState }
            if frozen {
                guard now >= item.createdAt, now < item.expiryDate else { throw Failure.invalidState }
                value.frozenAt = now
            } else if let start = item.frozenAt {
                guard now >= start else { throw Failure.invalidInput }
                let elapsed = now.timeIntervalSince(start)
                value.createdAt = item.createdAt.addingTimeInterval(elapsed)
                value.expiryDate = item.expiryDate.addingTimeInterval(elapsed)
                value.frozenAt = nil
            }
            value.isFrozen = frozen
        }
        try execute(.update(value), at: now, requestID: requestID)
    }
}
