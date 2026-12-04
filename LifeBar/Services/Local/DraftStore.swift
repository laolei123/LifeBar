import Foundation

struct ReviewItem: Codable, Identifiable, Sendable {
    var id = UUID()
    var source: WorkerItemDTO
    var originalName: String
    var timezone: String
    var startDate: Date
    var trackingEnd: Date?
    var committed = false
    init(source: WorkerItemDTO, timezone: String, now: Date = .now) {
        self.source = source; self.timezone = timezone; originalName = source.name; startDate = now
        trackingEnd = source.expiryDate.flatMap { WorkerDates.endOfDay($0, timezone: timezone) }
        if trackingEnd == nil, let days = source.cycleDays { trackingEnd = now.addingDays(days) }
    }
    var isValid: Bool {
        !source.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && source.name.count <= 200 &&
        source.quantity.isFinite && source.quantity > 0 && (source.priceUSD ?? 0).isFinite && (source.priceUSD ?? 0) >= 0 &&
        trackingEnd.map { $0 > startDate } == true
    }
    func snapshot() throws -> ItemSnapshot {
        guard isValid, let trackingEnd else { throw AIClientError.invalidResponse }
        let item = TrackedItem(id: id, name: source.name, category: source.category, icon: source.category == .food ? "food" : "gear",
            createdAt: startDate, expiryDate: trackingEnd, cycleDays: max(1, source.cycleDays ?? Int(ceil(trackingEnd.timeIntervalSince(startDate) / 86400))),
            estimatedPrice: source.priceUSD ?? 0)
        item.quantity = source.quantity; item.storageLocationRaw = source.storageLocation.rawValue
        item.dateBasisRaw = source.dateSource == .printed_expiry && source.expiryDate.flatMap({ WorkerDates.endOfDay($0, timezone: timezone) }) == trackingEnd ? DateBasis.actual.rawValue : DateBasis.estimated.rawValue
        item.sourceMetadata = try JSONEncoder().encode(source)
        return ItemSnapshot(item)
    }
}
enum WorkerDates {
    static func endOfDay(_ value: String, timezone: String) -> Date? {
        guard value.range(of: "^\\d{4}-\\d{2}-\\d{2}$", options: .regularExpression) != nil else { return nil }
        let parts = value.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let zone = TimeZone(identifier: timezone) else { return nil }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        guard let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              calendar.component(.year, from: date) == parts[0], calendar.component(.month, from: date) == parts[1],
              calendar.component(.day, from: date) == parts[2], let interval = calendar.dateInterval(of: .day, for: date) else { return nil }
        return interval.end.addingTimeInterval(-1)
    }
}
struct CaptureDraft: Codable, Identifiable, Sendable {
    enum Status: String, Codable, Sendable { case queued, processing, review, failed, complete }
    var id = UUID()
    var revision: Int64 = 0
    var createdAt = Date.now
    var imageData: Data?
    var ocrText = ""
    var rows: [ReviewItem] = []
    var status: Status = .queued
    var message: String?
    var provider: String?
    var timezone = TimeZone.current.identifier
}
struct VoiceDraft: Codable, Sendable {
    var text = ""
    var revision: Int64 = 0
    var parsedText: String?
    var rootConfirmation = false
    var operations: [PendingOperation] = []
}
actor DraftStore {
    private let directory: URL
    init(directory: URL) { self.directory = directory }
    func save(_ draft: CaptureDraft) throws {
        let name = draft.id.uuidString + ".json"
        let url = directory.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: url.path) {
            let old = try JSONDecoder().decode(CaptureDraft.self, from: Data(contentsOf: url))
            if old.revision > draft.revision { return }
        }
        try write(draft, name: name)
    }
    func captures() throws -> [CaptureDraft] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" && $0.lastPathComponent != "voice.json" }
            .map { try JSONDecoder().decode(CaptureDraft.self, from: Data(contentsOf: $0)) }
            .sorted { $0.createdAt < $1.createdAt }
    }
    func saveVoice(_ draft: VoiceDraft) throws {
        let existing = try voice()
        guard draft.revision >= existing.revision else { return }
        try write(draft, name: "voice.json")
    }
    func voice() throws -> VoiceDraft {
        let url = directory.appendingPathComponent("voice.json")
        return FileManager.default.fileExists(atPath: url.path) ? try JSONDecoder().decode(VoiceDraft.self, from: Data(contentsOf: url)) : VoiceDraft()
    }
    func remove(_ id: UUID) throws {
        let url = directory.appendingPathComponent(id.uuidString + ".json")
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
    private func write<T: Encodable>(_ value: T, name: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var folder = directory; var values = URLResourceValues(); values.isExcludedFromBackup = true; try folder.setResourceValues(values)
        let url = directory.appendingPathComponent(name)
        try JSONEncoder().encode(value).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
