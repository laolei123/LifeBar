import Foundation
import SwiftData

struct ItemSnapshot: Codable, Equatable, Sendable {
    var id: UUID
    var sourceMetadata: Data?
    var quantity: Double
    var storageLocationRaw: String
    var dateBasisRaw: String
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
    var resolvedAt: Date?
    var isSample: Bool

    init(_ item: TrackedItem) {
        id = item.id
        sourceMetadata = item.sourceMetadata
        quantity = item.quantity
        storageLocationRaw = item.storageLocationRaw
        dateBasisRaw = item.dateBasisRaw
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
        resolvedAt = item.resolvedAt
        isSample = item.isSample
    }

    enum CodingKeys: String, CodingKey {
        case id, sourceMetadata, quantity, storageLocationRaw, dateBasisRaw, name, categoryRaw, lifeBarTypeRaw, icon, createdAt, expiryDate, cycleDays, estimatedPrice, statusRaw, isFrozen, frozenAt, isUnopened, openedLifespanDays, photoData, resolvedAt, isSample
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        sourceMetadata = try values.decodeIfPresent(Data.self, forKey: .sourceMetadata)
        quantity = try values.decodeIfPresent(Double.self, forKey: .quantity) ?? 1
        storageLocationRaw = try values.decodeIfPresent(String.self, forKey: .storageLocationRaw) ?? StorageLocation.fridge.rawValue
        dateBasisRaw = try values.decodeIfPresent(String.self, forKey: .dateBasisRaw) ?? DateBasis.estimated.rawValue
        name = try values.decode(String.self, forKey: .name)
        categoryRaw = try values.decode(String.self, forKey: .categoryRaw)
        lifeBarTypeRaw = try values.decode(String.self, forKey: .lifeBarTypeRaw)
        icon = try values.decode(String.self, forKey: .icon)
        createdAt = try values.decode(Date.self, forKey: .createdAt)
        expiryDate = try values.decode(Date.self, forKey: .expiryDate)
        cycleDays = try values.decode(Int.self, forKey: .cycleDays)
        estimatedPrice = try values.decode(Double.self, forKey: .estimatedPrice)
        statusRaw = try values.decode(String.self, forKey: .statusRaw)
        isFrozen = try values.decode(Bool.self, forKey: .isFrozen)
        frozenAt = try values.decodeIfPresent(Date.self, forKey: .frozenAt)
        isUnopened = try values.decode(Bool.self, forKey: .isUnopened)
        openedLifespanDays = try values.decodeIfPresent(Int.self, forKey: .openedLifespanDays)
        photoData = try values.decodeIfPresent(Data.self, forKey: .photoData)
        resolvedAt = try values.decodeIfPresent(Date.self, forKey: .resolvedAt)
        isSample = try values.decode(Bool.self, forKey: .isSample)
    }

    func apply(to item: TrackedItem) {
        item.id = id
        item.sourceMetadata = sourceMetadata
        item.quantity = quantity
        item.storageLocationRaw = storageLocationRaw
        item.dateBasisRaw = dateBasisRaw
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
    var requestID: UUID?
    var resolution: Data?
    var kind: String
    var itemID: UUID?
    var timestamp: Date
    var before: Data?
    var after: Data?
    var undone: Bool
    var sequence: Int

    init(kind: String, itemID: UUID?, timestamp: Date, before: Data?, after: Data?, sequence: Int, requestID: UUID? = nil, resolution: Data? = nil) {
        self.id = UUID()
        self.requestID = requestID
        self.resolution = resolution
        self.kind = kind
        self.itemID = itemID
        self.timestamp = timestamp
        self.before = before
        self.after = after
        self.undone = false
        self.sequence = sequence
    }
}
