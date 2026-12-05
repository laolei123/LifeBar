import Foundation
import SwiftData
import CryptoKit

@Model
final class ItemImageAsset {
    @Attribute(.unique) var id: String
    @Attribute(.externalStorage) var bytes: Data
    init(bytes: Data) {
        id = Self.key(for: bytes)
        self.bytes = bytes
    }
    static func key(for bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }
}

/// Append-only lifecycle facts; Undo marks them reversed without erasing the record.
@Model
final class LifecycleHistoryEvent {
    @Attribute(.unique) var id: UUID
    var itemID: UUID
    var operationID: UUID
    var at: Date
    var data: Data
    var reversed: Bool = false
    init(itemID: UUID, operationID: UUID, event: LifecycleEvent) throws {
        id = event.id
        self.itemID = itemID
        self.operationID = operationID
        at = event.at
        data = try JSONEncoder().encode(event)
    }
}
