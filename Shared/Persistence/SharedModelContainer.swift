//
//  SharedModelContainer.swift
//  LifeBar — Shared (App + Widget targets)
//
//  One SwiftData store inside the App Group container, opened by both the main
//  app and the widget extension (each process gets its own ModelContainer
//  instance pointing at the same SQLite file).
//

import Foundation
import SwiftData
import OSLog

@MainActor
enum SharedModelContainer {

    static let schema = Schema([TrackedItem.self, OperationLog.self])
    static let storeName = "LifeBar"

    /// Use this everywhere (App, Widget TimelineProvider, AppIntents).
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
            groupContainer: .identifier(Config.appGroupID)
        )
        do {
            return try ModelContainer(for: schema, configurations: groupConfig)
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
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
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
