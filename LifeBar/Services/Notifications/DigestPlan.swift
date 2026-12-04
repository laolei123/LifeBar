import Foundation

struct DigestPreferences: Codable, Equatable, Sendable {
    var enabled = false
    var hour = 9
    var minute = 0
    var leadDays = 2
    var isValid: Bool { (0...23).contains(hour) && (0...59).contains(minute) && (1...3).contains(leadDays) }
}
struct DigestPlan: Equatable, Sendable {
    let id: String
    let fireDate: Date
    let timezone: String
    let title: String
    let body: String
    let urgentCount: Int
    var triggerComponents: DateComponents {
        var calendar = Calendar.current
        calendar.timeZone = TimeZone(identifier: timezone) ?? .current
        // Omitting timeZone lets iOS keep the chosen local hour after travel.
        return calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
    }
}
enum DigestPlanner {
    static let identifierPrefix = "lifebar.digest."
    static func plans(items: [WidgetItem], preferences: DigestPreferences, now: Date, calendar: Calendar = .current) -> [DigestPlan] {
        guard preferences.enabled, preferences.isValid else { return [] }
        return (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)),
                  let fire = calendar.date(bySettingHour: preferences.hour, minute: preferences.minute, second: 0, of: day), fire > now,
                  let cutoff = calendar.date(byAdding: .day, value: preferences.leadDays + 1, to: calendar.startOfDay(for: fire)) else { return nil }
            let urgent = items.filter { !$0.isSample && $0.frozenAt == nil && $0.start <= fire && $0.end < cutoff }
                .sorted { $0.end == $1.end ? $0.name < $1.name : $0.end < $1.end }
            guard !urgent.isEmpty else { return nil }
            let names = urgent.prefix(3).map { item -> String in
                let days = LifeBarClock.daysLeft(end: item.end, reference: fire, calendar: calendar)
                let label: String
                if item.lifecycle == .cycle && item.end <= fire { label = "reset due" }
                else if calendar.isDate(item.end, inSameDayAs: fire) { label = "today" }
                else if days < 0 { label = "overdue" }
                else { label = "\(days)d left" }
                return "\(String(item.name.prefix(32))) (\(label))"
            }.joined(separator: ", ")
            let more = urgent.count > 3 ? ", +\(urgent.count - 3) more" : ""
            return DigestPlan(id: identifierPrefix + String(Int(day.timeIntervalSince1970)), fireDate: fire,
                timezone: calendar.timeZone.identifier, title: "LifeBar · Daily check-in",
                body: "\(urgent.count) \(urgent.count == 1 ? "item needs" : "items need") attention today: \(names)\(more).",
                urgentCount: urgent.count)
        }
    }
}
