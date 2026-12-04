import Foundation
import CryptoKit

enum WidgetBridgeConfig {
    static let appGroupID = "group.com.leisir.lifebar"
    static let kind = "LifeBarUrgent"
}
enum WidgetTheme: String, Codable, Sendable { case minimalist, pixel }
enum WidgetLifecycle: String, Codable, Sendable { case expiry, cycle }
enum LifeBarClock {
    static func progress(start: Date, end: Date, frozenAt: Date?, at now: Date) -> Double {
        let remaining = end.timeIntervalSince(frozenAt ?? now)
        let ratio = remaining / max(end.timeIntervalSince(start), 1)
        return ratio.isFinite ? max(0, min(1, ratio)) : 0
    }
    static func daysLeft(end: Date, reference: Date, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: reference), to: calendar.startOfDay(for: end)).day ?? 0
    }
    static func nextMidnight(after date: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) ?? date.addingTimeInterval(86400)
    }
}
struct WidgetItem: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let name: String
    let start: Date
    let end: Date
    let frozenAt: Date?
    let lifecycle: WidgetLifecycle
    let dateBadge: String
    let storageLocation: String
    let quantity: Double
    let estimatedValue: Double
    let isSample: Bool
    let remainingHP: Double
    let daysLeft: Int
    func hp(at date: Date) -> Double { LifeBarClock.progress(start: start, end: end, frozenAt: frozenAt, at: date) }
    func isUrgent(at date: Date, leadDays: Int = 2) -> Bool {
        frozenAt == nil && (hp(at: date) < 0.2 || end <= date.addingTimeInterval(Double(leadDays) * 86400))
    }
    func remainingLabel(at date: Date, calendar: Calendar = .current) -> String {
        if frozenAt != nil { return "Paused" }
        let days = LifeBarClock.daysLeft(end: end, reference: date, calendar: calendar)
        if end <= date { return lifecycle == .cycle ? "Reset due" : "Overdue" }
        return days <= 0 ? "Today" : "\(days)d left"
    }
    func stateToken() throws -> String {
        // Exclude time-derived fields so time passing alone does not invalidate a tap.
        struct State: Encodable {
            let id: UUID; let name: String; let start: Date; let end: Date; let frozenAt: Date?
            let lifecycle: WidgetLifecycle; let dateBadge: String; let storageLocation: String
            let quantity: Double; let estimatedValue: Double
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(State(id: id, name: name, start: start, end: end, frozenAt: frozenAt,
            lifecycle: lifecycle, dateBadge: dateBadge, storageLocation: storageLocation, quantity: quantity, estimatedValue: estimatedValue))
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
struct WidgetSnapshot: Codable, Equatable, Sendable {
    let schemaVersion: Int
    var revision: UUID
    var generatedAt: Date
    var theme: WidgetTheme
    let items: [WidgetItem]
    let totalActiveCount: Int
    let urgentCount: Int
    init(items: [WidgetItem], theme: WidgetTheme, at date: Date = .now) {
        schemaVersion = 1; revision = UUID(); generatedAt = date; self.theme = theme; self.items = items
        totalActiveCount = items.count; urgentCount = items.filter { $0.isUrgent(at: date) }.count
    }
    func urgentItems(at date: Date) -> [WidgetItem] {
        items.filter { $0.isUrgent(at: date) }.sorted {
            let lhs = $0.hp(at: date), rhs = $1.hp(at: date)
            if lhs != rhs { return lhs < rhs }
            if $0.end != $1.end { return $0.end < $1.end }
            if $0.name != $1.name { return $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            return $0.id.uuidString < $1.id.uuidString
        }
    }
}
enum LifeBarRoute: Equatable, Sendable {
    case today, item(UUID)
    init?(url: URL) {
        guard url.scheme?.lowercased() == "lifebar", url.query == nil, url.fragment == nil else { return nil }
        if url.host == "today", url.path.isEmpty || url.path == "/" { self = .today }
        else if url.host == "item", url.pathComponents.count == 2, let id = UUID(uuidString: url.lastPathComponent) { self = .item(id) }
        else { return nil }
    }
    var url: URL? {
        switch self {
        case .today: URL(string: "lifebar://today")
        case .item(let id): URL(string: "lifebar://item/\(id.uuidString)")
        }
    }
}
