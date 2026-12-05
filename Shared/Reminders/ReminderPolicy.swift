import Foundation

enum ReminderAction: String, Codable, CaseIterable, Sendable {
    case stillEnough, runningLow, usedUp, replenished, completed, later
}
struct ReminderPreferences: Codable, Equatable, Sendable {
    var enabled: Bool = false
    var leadDays: Int = 3
    var hour: Int = 9
    var minute: Int = 0
    var quietStartHour: Int = 22
    var quietEndHour: Int = 8
}
struct ReminderCandidate: Equatable, Sendable {
    var itemID: UUID
    var name: String
    var kind: PrimaryLifecycleType
    var recommendedAt: Date
    var estimated: Bool
    var deduplicationKey: String
}
struct DigestPlan: Equatable, Sendable {
    var scheduledAt: Date
    var candidates: [ReminderCandidate]
    var title: String { "LifeBar: a few things to check" }
    var body: String { candidates.prefix(3).map(\.name).joined(separator: ", ") }
}
enum ReminderPolicy {
    /// Planning only: notification authorization, scheduling and system actions are future integrations.
    static func plan(items: [ItemSnapshot], preferences: ReminderPreferences, now: Date,
                     calendar: Calendar = .current, deliveredKeys: Set<String> = [], snoozedUntil: [UUID: Date] = [:]) throws -> DigestPlan? {
        guard preferences.enabled, preferences.leadDays >= 0, (0...23).contains(preferences.hour),
              (0...59).contains(preferences.minute), (0...23).contains(preferences.quietStartHour),
              (0...23).contains(preferences.quietEndHour) else { return nil }
        guard var scheduled = calendar.nextDate(after: now, matching: DateComponents(hour: preferences.hour, minute: preferences.minute), matchingPolicy: .nextTime) else { return nil }
        let hour = calendar.component(.hour, from: scheduled)
        let quiet = preferences.quietStartHour < preferences.quietEndHour ?
            (hour >= preferences.quietStartHour && hour < preferences.quietEndHour) :
            (preferences.quietStartHour != preferences.quietEndHour && (hour >= preferences.quietStartHour || hour < preferences.quietEndHour))
        if quiet {
            guard let next = calendar.nextDate(after: scheduled, matching: DateComponents(hour: preferences.quietEndHour, minute: 0), matchingPolicy: .nextTime) else { return nil }
            scheduled = next
        }
        var candidates: [ReminderCandidate] = []
        for item in items where item.statusRaw == "active" && !item.isSample {
            let record = try item.makeItem().lifecycleRecord()
            let assessment = LifecycleEngine.evaluate(record, createdAt: item.createdAt, at: now, calendar: calendar)
            guard let kind = record.primaryType, let range = assessment.deadlineRange else { continue }
            let lead = calendar.date(byAdding: .day, value: -preferences.leadDays, to: range.earliest) ?? range.earliest
            guard lead <= scheduled, snoozedUntil[item.id].map({ $0 <= scheduled }) ?? true else { continue }
            // Stable for a lifecycle period: low progress alone never causes repeated notifications.
            let key = "\(item.id.uuidString):\(kind.rawValue):\(range.earliest.timeIntervalSince1970.bitPattern)"
            guard !deliveredKeys.contains(key) else { continue }
            candidates.append(ReminderCandidate(itemID: item.id, name: item.name, kind: kind,
                recommendedAt: lead, estimated: assessment.verification != .verified, deduplicationKey: key))
        }
        guard !candidates.isEmpty else { return nil }
        return DigestPlan(scheduledAt: scheduled, candidates: candidates.sorted { $0.recommendedAt < $1.recommendedAt })
    }
}
/// System extensions send intent values to the single main-app writer; cross-process database writes are disabled.
struct SystemActionRequest: Codable, Sendable {
    var id: UUID
    var itemID: UUID
    var action: ReminderAction
    var requestedAt: Date
}
