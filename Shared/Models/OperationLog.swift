import Foundation
import SwiftData

struct ItemSnapshot: Codable, Equatable, Sendable {
    var id: UUID
    var name: String
    var categoryRaw: String
    var lifeBarTypeRaw: String
    var icon: String
    var createdAt: Date
    var expiryDate: Date
    var cycleDays: Int
    var estimatedPrice: Double
    var statusRaw: String
    var isFrozen: Bool
    var frozenAt: Date?
    var isUnopened: Bool
    var openedLifespanDays: Int?
    var photoData: Data?
    var lifecycleData: Data?
    var imageAssetID: String?
    var householdData: Data?
    var resolvedAt: Date?
    var isSample: Bool

    init(_ item: TrackedItem) {
        id = item.id
        name = item.name
        categoryRaw = item.categoryRaw
        lifeBarTypeRaw = item.lifeBarTypeRaw
        icon = item.icon
        createdAt = item.createdAt
        expiryDate = item.expiryDate
        cycleDays = item.cycleDays
        estimatedPrice = item.estimatedPrice
        statusRaw = item.statusRaw
        isFrozen = item.isFrozen
        frozenAt = item.frozenAt
        isUnopened = item.isUnopened
        openedLifespanDays = item.openedLifespanDays
        photoData = item.photoData
        lifecycleData = item.lifecycleData
        imageAssetID = item.imageAssetID
        householdData = item.householdData
        resolvedAt = item.resolvedAt
        isSample = item.isSample
    }

    func apply(to item: TrackedItem) {
        item.id = id
        item.name = name
        item.categoryRaw = categoryRaw
        item.lifeBarTypeRaw = lifeBarTypeRaw
        item.icon = icon
        item.createdAt = createdAt
        item.expiryDate = expiryDate
        item.cycleDays = cycleDays
        item.estimatedPrice = estimatedPrice
        item.statusRaw = statusRaw
        item.isFrozen = isFrozen
        item.frozenAt = frozenAt
        item.isUnopened = isUnopened
        item.openedLifespanDays = openedLifespanDays
        item.photoData = photoData
        item.lifecycleData = lifecycleData
        item.imageAssetID = imageAssetID
        item.householdData = householdData
        item.resolvedAt = resolvedAt
        item.isSample = isSample
    }

    func makeItem() -> TrackedItem {
        let item = TrackedItem(name: name, category: .food, icon: icon,
                               createdAt: createdAt, expiryDate: expiryDate, cycleDays: cycleDays)
        apply(to: item)
        return item
    }
}

@Model
final class OperationLog {
    @Attribute(.unique) var id: UUID
    var kind: String
    var itemID: UUID?
    var timestamp: Date
    var before: Data?
    var after: Data?
    var undone: Bool
    var sequence: Int
    var requestID: UUID?

    init(kind: String, itemID: UUID?, timestamp: Date, before: Data?, after: Data?, sequence: Int) {
        self.id = UUID()
        self.kind = kind
        self.itemID = itemID
        self.timestamp = timestamp
        self.before = before
        self.after = after
        self.undone = false
        self.sequence = sequence
    }
}

struct ItemChange: Codable, Equatable, Sendable {
    var id: UUID
    var before: ItemSnapshot?
    var after: ItemSnapshot?
}
struct OperationBatch: Codable, Equatable, Sendable {
    var version: Int = 2
    var changes: [ItemChange]
}
