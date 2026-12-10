//
//  SharedModelContainer.swift
//  LifeBar — Shared (App + Widget targets)
//
//  Main-app-owned SwiftData store in the App Group. Future extensions must
//  use snapshots/pending actions until cross-process coordination is verified.
//

import Foundation
import SwiftData
import OSLog

@MainActor
enum SharedModelContainer {

    static let schema = Schema([TrackedItem.self, OperationLog.self, ItemImageAsset.self, LifecycleHistoryEvent.self, HouseholdWorkspace.self])
    static let storeName = "LifeBar"

    /// Main app only. No cross-process writes are enabled in Phase 1.5.
    static let shared: Result<ModelContainer, Error> = Result { try makePersistent() }

    private static let log = Logger(subsystem: "com.leisir.lifebar", category: "Persistence")

    enum StorageError: Error { case appGroupUnavailable }

    private static func makePersistent() throws -> ModelContainer {
        guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Config.appGroupID) != nil
        else { throw StorageError.appGroupUnavailable }
        let groupConfig = ModelConfiguration(
            storeName,
            schema: schema,
            isStoredInMemoryOnly: false,
            groupContainer: .identifier(Config.appGroupID),
            cloudKitDatabase: .none
        )
        do {
            let container = try ModelContainer(for: schema, configurations: groupConfig)
            try Phase15Migration.migrate(container: container)
            return container
        } catch {
            // Never silently create a second private database: app and widget
            // must either use the same App Group store or report failure.
            log.error("Shared store unavailable: \(error.localizedDescription, privacy: .public)")
            throw error
        }
    }

    /// In-memory container for SwiftUI previews and unit tests.
    @MainActor
    static func inMemory(seedSamples: Bool = false) -> ModelContainer {
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        do {
            let container = try ModelContainer(for: schema, configurations: config)
            if seedSamples {
                try SampleFridgeSeeder.insertSamples(into: container.mainContext)
            }
            return container
        } catch {
            fatalError("Unable to create in-memory container: \(error)")
        }
    }
}
