import Foundation
import UserNotifications
import WidgetKit
import SwiftUI

@MainActor
final class SystemSurfaces {
    static let shared = SystemSurfaces()
    private let center = UNUserNotificationCenter.current()
    private var generation = 0
    private var scheduleTail: Task<Void, Error>?
    func refresh(items: [ItemSnapshot], theme: String) async throws {
        let now = Date()
        let rows = try items.filter { $0.statusRaw == "active" && !$0.isSample }.compactMap { snapshot -> WidgetLifeRow? in
            let record = try snapshot.makeItem().lifecycleRecord()
            let assessment = LifecycleEngine.evaluate(record, createdAt: snapshot.createdAt, at: now)
            guard record.primaryType != nil, let deadline = assessment.deadlineRange?.earliest else { return nil }
            var start: Date?
            if let fraction = assessment.progress?.lower, fraction > 0, deadline > now { start = deadline.addingTimeInterval(-deadline.timeIntervalSince(now) / fraction) }
            return WidgetLifeRow(id: snapshot.id, name: snapshot.name, deadline: deadline, progressStart: start,
                progressKnown: assessment.progress != nil, meaning: assessment.dateMeaning ?? "Recorded date", estimated: assessment.verification != .verified)
        }
        try WidgetSnapshotStore().write(WidgetSnapshot(generatedAt: now, theme: theme, rows: rows))
        WidgetCenter.shared.reloadTimelines(ofKind: "LifeBarDates")
        let previous = scheduleTail
        let task = Task {
            if let previous { do { try await previous.value } catch { /* A newer schedule can recover a prior failure. */ } }
            try await self.schedule(items: items, now: now)
        }
        scheduleTail = task
        try await task.value
    }
    func requestPermission() async throws -> Bool { try await center.requestAuthorization(options: [.alert, .sound]) }
    private func schedule(items: [ItemSnapshot], now: Date) async throws {
        generation += 1; let current = generation
        let defaults = UserDefaults.appGroup
        var preferences = ReminderPreferences()
        preferences.enabled = defaults.bool(forKey: "digestEnabled")
        preferences.hour = defaults.object(forKey: "digestHour") as? Int ?? 9
        preferences.leadDays = defaults.object(forKey: "digestLeadDays") as? Int ?? 3
        let permission = await center.notificationSettings()
        guard generation == current else { return }
        var pastKeys = defaults.stringArray(forKey: "digestPastPeriodKeys") ?? []
        if let last = defaults.object(forKey: "digestScheduledAt") as? Date, last <= now {
            pastKeys += defaults.stringArray(forKey: "digestScheduledPeriodKeys") ?? []
            defaults.set(Array(Set(pastKeys)), forKey: "digestPastPeriodKeys")
        }
        center.removePendingNotificationRequests(withIdentifiers: ["lifebar.digest.current"])
        guard preferences.enabled, [.authorized, .provisional, .ephemeral].contains(permission.authorizationStatus),
              let plan = try ReminderPolicy.plan(items: items, preferences: preferences, now: now, deliveredKeys: Set(pastKeys)) else { return }
        let content = UNMutableNotificationContent()
        content.title = plan.title; content.body = plan.body; content.sound = .default
        content.userInfo = ["route": "lifebar://today"]
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: plan.scheduledAt)
        try await center.add(UNNotificationRequest(identifier: "lifebar.digest.current", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)))
        guard generation == current else { return }
        defaults.set(plan.scheduledAt, forKey: "digestScheduledAt")
        defaults.set(plan.candidates.map(\.deduplicationKey), forKey: "digestScheduledPeriodKeys")
    }
}
@MainActor
struct ReminderSettingsView: View {
    @Environment(\.modelContext) private var context
    @AppStorage("digestEnabled", store: .appGroup) private var enabled = false
    @AppStorage("digestHour", store: .appGroup) private var hour = 9
    @AppStorage("digestLeadDays", store: .appGroup) private var lead = 3
    @State private var message: String?
    var body: some View {
        Form {
            Toggle("Optional date reminders", isOn: $enabled)
            Stepper("Reminder hour: \(hour):00", value: $hour, in: 0...23)
            Stepper("Remind \(lead) days before", value: $lead, in: 0...30)
            Button("Enable notifications / update schedule") {
                Task {
                    do {
                        if enabled {
                            let allowed = try await SystemSurfaces.shared.requestPermission()
                            guard allowed else { message = "Notification access is off. You can change it in iOS Settings."; return }
                        }
                        let items = try ItemOperations(container: context.container).execute(.query)
                        try await SystemSurfaces.shared.refresh(items: items, theme: UserDefaults.appGroup.string(forKey: "selectedTheme") ?? "minimal")
                        message = enabled ? "Reminder schedule updated. iOS controls delivery." : "Reminders are off."
                    } catch { message = error.localizedDescription }
                }
            }
            Text("Optional date checks never infer stock depletion or change expiry evidence. Quiet hours are respected; each recorded lifecycle period is not repeatedly scheduled after its planned time passes.").font(.footnote)
            if let message { Text(message) }
        }.navigationTitle("Reminders")
        .onChange(of: enabled) { _, value in Task { await reschedule(requestPermission: value) } }
        .onChange(of: hour) { _, _ in Task { await reschedule(requestPermission: false) } }
        .onChange(of: lead) { _, _ in Task { await reschedule(requestPermission: false) } }
    }
    private func reschedule(requestPermission: Bool) async {
        do {
            if requestPermission { guard try await SystemSurfaces.shared.requestPermission() else { message = "Notifications are off in iOS Settings."; return } }
            let items = try ItemOperations(container: context.container).execute(.query)
            try await SystemSurfaces.shared.refresh(items: items, theme: UserDefaults.appGroup.string(forKey: "selectedTheme") ?? "minimal")
        } catch { message = error.localizedDescription }
    }

}
