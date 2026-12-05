import Foundation
import SwiftData

/// App/UI entry point. Compatibility quantity commands remain in ItemOperations solely for old clients/history.
@MainActor
final class MVPItemService {
    private let operations: ItemOperations
    init(container: ModelContainer) { operations = ItemOperations(container: container) }
    @discardableResult
    func add(_ snapshot: ItemSnapshot, at now: Date = .now) throws -> [ItemSnapshot] {
        try MVPScope.validateNewItem(snapshot.makeItem())
        return try operations.execute(.add(snapshot), at: now)
    }
    func update(_ snapshot: ItemSnapshot, at now: Date = .now) throws {
        guard let existing = try operations.execute(.query).first(where: { $0.id == snapshot.id }) else { throw ItemOperations.Failure.missingItem }
        try MVPScope.validateUpdate(before: existing.makeItem().lifecycleRecord(), after: snapshot.makeItem().lifecycleRecord())
        try operations.execute(.update(snapshot), at: now)
    }
    func complete(_ id: UUID, happenedAt: Date? = .now, at now: Date = .now) throws {
        try operations.execute(.complete(id, happenedAt: happenedAt, outcome: .usedUp), at: now)
    }
    func open(_ id: UUID, on date: Date = .now, at now: Date = .now) throws { try operations.execute(.openOn(id, date), at: now) }
    func reset(_ id: UUID, at now: Date = .now) throws { try operations.execute(.reset(id), at: now) }
    func stillHere(_ id: UUID, at now: Date = .now) throws { try operations.execute(.seen(id), at: now) }
    @discardableResult func undo() throws -> Bool { try operations.undo() }
}
