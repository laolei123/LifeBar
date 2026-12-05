import Foundation
import SwiftData

/// Additive, idempotent content migration. Original IDs, columns, dates and old log bytes are retained.
/// SwiftData's on-disk additive schema migration must be verified against a Phase 1 store on macOS.
@MainActor
enum Phase15Migration {
    static func migrate(container: ModelContainer) throws {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        do {
            let pending = try context.fetch(FetchDescriptor<TrackedItem>(predicate: #Predicate { $0.lifecycleData == nil }))
            for item in pending {
                var record = try item.lifecycleRecord()
                if item.isFrozen {
                    record.storage.condition = .frozen
                    record.storage.evidence = Evidence(source: .legacy, verification: .needsConfirmation)
                }
                // A legacy date has unknown provenance. Keep it visible for review, never upgrade it to printed/verified.
                try item.setLifecycleRecord(record)
                if let bytes = item.photoData {
                    let key = ItemImageAsset.key(for: bytes)
                    if try context.fetchCount(FetchDescriptor<ItemImageAsset>(predicate: #Predicate { $0.id == key })) == 0 {
                        context.insert(ItemImageAsset(bytes: bytes))
                    }
                    item.imageAssetID = key; item.photoData = nil
                }
            }
            try context.save()
        } catch { context.rollback(); throw error }
    }
}
