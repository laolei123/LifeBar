import Foundation

struct WidgetLifeRow: Codable, Identifiable, Sendable {
    var id: UUID
    var name: String
    var deadline: Date
    var progressStart: Date?
    var progressKnown: Bool
    var meaning: String
    var estimated: Bool
    func progress(at now: Date) -> Double? {
        guard progressKnown else { return nil }
        guard let start = progressStart, deadline > start else { return deadline <= now ? 0 : nil }
        return max(0, min(1, deadline.timeIntervalSince(now) / deadline.timeIntervalSince(start)))
    }
}
struct WidgetSnapshot: Codable, Sendable {
    var version = 1
    var generatedAt: Date
    var theme: String
    var rows: [WidgetLifeRow]
}
/// App is the only writer. The widget reads a protected, versioned projection, never SwiftData.
struct WidgetSnapshotStore: Sendable {
    enum Failure: Error { case appGroupUnavailable, unsupportedVersion }
    private func url() throws -> URL {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.leisir.lifebar") else { throw Failure.appGroupUnavailable }
        return container.appendingPathComponent("lifebar-widget-v1.json")
    }
    func write(_ value: WidgetSnapshot) throws {
        try JSONEncoder().encode(value).write(to: url(), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    func read() throws -> WidgetSnapshot? {
        let file = try url()
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        let value = try JSONDecoder().decode(WidgetSnapshot.self, from: Data(contentsOf: file))
        guard value.version == 1 else { throw Failure.unsupportedVersion }; return value
    }
}
