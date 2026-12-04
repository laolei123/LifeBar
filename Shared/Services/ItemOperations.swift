import Foundation
import SwiftData

/// All mutations and their log entry are saved together in a dedicated context.
/// Pass value snapshots across actor boundaries, never SwiftData model objects.
@MainActor
final class ItemOperations {
    enum Failure: Error { case missingItem, invalidState, invalidInput, undoConflict }
    enum Command {
        case add(ItemSnapshot)
        case update(ItemSnapshot)
        case consume(UUID)
        case discard(UUID)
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
    func execute(_ command: Command, at now: Date = .now) throws -> [ItemSnapshot] {
        do {
            guard now.timeIntervalSinceReferenceDate.isFinite else { throw Failure.invalidInput }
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
            case .consume(let id), .discard(let id):
                let existing = try find(id)
                guard existing.status == .active else { throw Failure.invalidState }
                before = ItemSnapshot(existing)
                if case .consume = command {
                    kind = "Consume"
                    existing.status = .consumed
                } else {
                    kind = "Discard"
                    existing.status = .discarded
                }
                existing.resolvedAt = now
                existing.isFrozen = false
                existing.frozenAt = nil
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
                                   sequence: try nextSequence())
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
