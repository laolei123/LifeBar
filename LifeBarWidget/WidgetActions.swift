import AppIntents
import WidgetKit
import Foundation

struct ConsumeWidgetItemIntent: AppIntent {
    static let title: LocalizedStringResource = "Consume item"
    static let openAppWhenRun: Bool = false
    static let isDiscoverable = false
    @Parameter(title: "Item ID") var itemID: String
    @Parameter(title: "Expected state") var expectedToken: String
    @Parameter(title: "Snapshot revision") var snapshotRevision: String
    init() { itemID = ""; expectedToken = ""; snapshotRevision = "" }
    init(itemID: UUID, expectedToken: String, revision: UUID) {
        self.itemID = itemID.uuidString; self.expectedToken = expectedToken; snapshotRevision = revision.uuidString
    }
    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: itemID), let revision = UUID(uuidString: snapshotRevision), !expectedToken.isEmpty else { throw WidgetSnapshotStore.Failure.staleItem }
        try WidgetSnapshotStore().enqueue(kind: .consume, itemID: id, expectedToken: expectedToken, sourceRevision: revision)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
struct ResetWidgetCycleIntent: AppIntent {
    static let title: LocalizedStringResource = "Reset cycle"
    static let openAppWhenRun: Bool = false
    static let isDiscoverable = false
    @Parameter(title: "Item ID") var itemID: String
    @Parameter(title: "Expected state") var expectedToken: String
    @Parameter(title: "Snapshot revision") var snapshotRevision: String
    init() { itemID = ""; expectedToken = ""; snapshotRevision = "" }
    init(itemID: UUID, expectedToken: String, revision: UUID) {
        self.itemID = itemID.uuidString; self.expectedToken = expectedToken; snapshotRevision = revision.uuidString
    }
    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: itemID), let revision = UUID(uuidString: snapshotRevision), !expectedToken.isEmpty else { throw WidgetSnapshotStore.Failure.staleItem }
        try WidgetSnapshotStore().enqueue(kind: .reset, itemID: id, expectedToken: expectedToken, sourceRevision: revision)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
