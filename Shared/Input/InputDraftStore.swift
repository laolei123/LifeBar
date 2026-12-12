import Foundation

struct InputDraftPage: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    var text: String
    var imageReference: String? = nil
    var originalText: String? = nil
}
struct InputDraft: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    var method: InputMethod
    var text: String
    var imageReferences: [String] = []
    var pages: [InputDraftPage]? = nil
    var reviewData: Data? = nil
    var updatedAt: Date
}
/// Local atomic draft file. Save before network work, remove only after a successful local transaction.
actor InputDraftStore {
    private let directory: URL
    init(directory: URL) { self.directory = directory }
    func save(_ draft: InputDraft) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(draft)
        try data.write(to: directory.appendingPathComponent(draft.id.uuidString).appendingPathExtension("json"), options: [.atomic, .completeFileProtection])
    }
    func recover() throws -> [InputDraft] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .map { try JSONDecoder().decode(InputDraft.self, from: Data(contentsOf: $0)) }
            .sorted { $0.updatedAt > $1.updatedAt }
    }
    func remove(_ id: UUID) throws {
        let url = directory.appendingPathComponent(id.uuidString).appendingPathExtension("json")
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}
