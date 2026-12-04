import Foundation
import CryptoKit

struct QueuedWidgetAction: Codable, Equatable, Identifiable, Sendable {
    enum Kind: String, Codable, Sendable { case consume, reset }
    let id: UUID
    let itemID: UUID
    let kind: Kind
    let expectedToken: String
    let createdAt: Date
}
/// Snapshot has one writer (the app). Queue entries each have their own atomic file.
struct WidgetSnapshotStore: Sendable {
    enum Failure: LocalizedError {
        case unavailable, unsupportedVersion, staleItem
        var errorDescription: String? {
            switch self {
            case .unavailable: "The shared App Group is unavailable. Open LifeBar to check setup."
            case .unsupportedVersion: "Update LifeBar to read this widget snapshot."
            case .staleItem: "This widget item changed. Open LifeBar to refresh it."
            }
        }
    }
    let directory: URL
    let isShared: Bool
    init(directory: URL, isShared: Bool = true) { self.directory = directory; self.isShared = isShared }
    init() {
        if let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetBridgeConfig.appGroupID) {
            directory = group.appendingPathComponent("WidgetBridge", isDirectory: true); isShared = true
        } else {
            // Safe local preview fallback; interactive actions are disabled here.
            directory = URL.cachesDirectory.appendingPathComponent("LifeBarWidgetPreview", isDirectory: true); isShared = false
        }
    }
    func read() throws -> WidgetSnapshot? {
        let url = directory.appendingPathComponent("snapshot.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let snapshot = try JSONDecoder().decode(WidgetSnapshot.self, from: Data(contentsOf: url))
        guard snapshot.schemaVersion == 1 else { throw Failure.unsupportedVersion }
        return snapshot
    }
    func write(_ snapshot: WidgetSnapshot) throws { try writeFile(snapshot, to: directory.appendingPathComponent("snapshot.json")) }
    func updateTheme(_ theme: WidgetTheme) throws {
        guard var snapshot = try read() else { return }
        snapshot.theme = theme; snapshot.revision = UUID(); snapshot.generatedAt = .now
        try write(snapshot)
    }
    @discardableResult
    func enqueue(kind: QueuedWidgetAction.Kind, itemID: UUID, expectedToken: String? = nil, sourceRevision: UUID? = nil, at date: Date = .now) throws -> QueuedWidgetAction {
        guard isShared else { throw Failure.unavailable }
        guard let snapshot = try read(), let item = snapshot.items.first(where: { $0.id == itemID }),
              item.isUrgent(at: date), date >= item.start,
              (kind == .consume ? item.lifecycle == .expiry : item.lifecycle == .cycle) else { throw Failure.staleItem }
        let token = try item.stateToken()
        guard expectedToken == nil || expectedToken == token else { throw Failure.staleItem }
        // Coalesce simultaneous taps on the same revision; a new app/Undo snapshot
        // creates a fresh ID so an intentional later action remains possible.
        let digest = SHA256.hash(data: Data("\(sourceRevision ?? snapshot.revision)|\(itemID)|\(kind.rawValue)".utf8))
        let b = Array(digest.prefix(16))
        let id = UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
        let action = QueuedWidgetAction(id: id, itemID: itemID, kind: kind, expectedToken: token, createdAt: date)
        try writeFile(action, to: queueURL.appendingPathComponent(id.uuidString + ".json"))
        return action
    }
    func pending() throws -> [QueuedWidgetAction] {
        guard FileManager.default.fileExists(atPath: queueURL.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: queueURL, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .map { try JSONDecoder().decode(QueuedWidgetAction.self, from: Data(contentsOf: $0)) }
            .sorted { $0.createdAt == $1.createdAt ? $0.id.uuidString < $1.id.uuidString : $0.createdAt < $1.createdAt }
    }
    func acknowledge(_ action: QueuedWidgetAction) throws {
        let url = queueURL.appendingPathComponent(action.id.uuidString + ".json")
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
    func reject(_ action: QueuedWidgetAction) throws {
        try writeFile(action, to: directory.appendingPathComponent("Rejected", isDirectory: true).appendingPathComponent(action.id.uuidString + ".json"))
        try acknowledge(action)
    }
    private var queueURL: URL { directory.appendingPathComponent("Pending", isDirectory: true) }
    private func writeFile<T: Encodable>(_ value: T, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
