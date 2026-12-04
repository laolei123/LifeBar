import Foundation

actor CorrectionMemoryStore {
    struct Correction: Codable, Sendable { let name: String; let category: ItemCategory; let location: StorageLocation }
    private let url: URL
    init(url: URL) { self.url = url }
    private func key(_ name: String) -> String { name.trimmingCharacters(in: .whitespacesAndNewlines).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX")) }
    private func read() throws -> [String: Correction] {
        if !FileManager.default.fileExists(atPath: url.path) { return [:] }
        return try JSONDecoder().decode([String: Correction].self, from: Data(contentsOf: url))
    }
    func remember(original: String, corrected: WorkerItemDTO) throws {
        guard !key(original).isEmpty else { return }
        var entries = try read()
        entries[key(original)] = Correction(name: corrected.name, category: corrected.category, location: corrected.storageLocation)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(entries).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    func apply(to item: WorkerItemDTO) throws -> WorkerItemDTO {
        guard let value = try read()[key(item.name)] else { return item }
        var result = item; result.name = value.name; result.category = value.category; result.storageLocation = value.location
        // Memory improves suggestions, never dates or the user's confirmation decision.
        result.needsReview = true; return result
    }
}
