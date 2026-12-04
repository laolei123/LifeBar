import Foundation
import Observation
@preconcurrency import UserNotifications

enum DigestPermission: String, Sendable { case notDetermined, allowed, denied }
protocol DigestScheduling: Sendable {
    func permission() async -> DigestPermission
    func requestPermission() async throws -> Bool
    func replace(_ plans: [DigestPlan]) async throws
}
actor SystemDigestScheduler: DigestScheduling {
    private let center = UNUserNotificationCenter.current()
    private var tail: Task<Void, Error>?
    func permission() async -> DigestPermission {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return .allowed
        case .denied: return .denied
        case .notDetermined: return .notDetermined
        @unknown default: return .denied
        }
    }
    func requestPermission() async throws -> Bool { try await center.requestAuthorization(options: [.alert, .sound]) }
    func replace(_ plans: [DigestPlan]) async throws {
        // Serialize the whole asynchronous replace operation, not just its entry.
        let previous = tail
        let task = Task {
            if let previous { do { try await previous.value } catch { /* New schedule can recover a previous failure. */ } }
            try await self.replaceNow(plans)
        }
        tail = task
        try await task.value
    }
    private func replaceNow(_ plans: [DigestPlan]) async throws {
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.filter { $0.identifier.hasPrefix(DigestPlanner.identifierPrefix) }.map(\.identifier))
        for plan in plans {
            let content = UNMutableNotificationContent()
            content.title = plan.title; content.body = plan.body; content.sound = .default
            content.threadIdentifier = "lifebar.digest"
            content.userInfo = ["route": "lifebar://today"]
            let trigger = UNCalendarNotificationTrigger(dateMatching: plan.triggerComponents, repeats: false)
            try await center.add(UNNotificationRequest(identifier: plan.id, content: content, trigger: trigger))
        }
    }
}
@MainActor
@Observable
final class NotificationManager {
    private(set) var preferences: DigestPreferences
    private(set) var permission: DigestPermission = .notDetermined
    private(set) var scheduledCount = 0
    var message: String?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let scheduler: any DigestScheduling
    @ObservationIgnored private var items: [WidgetItem] = []
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var plannedDates: [Date]
    @ObservationIgnored private var pastPlannedDates: [Date]
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private var task: Task<Void, Never>?
    init(defaults: UserDefaults = .appGroup, scheduler: any DigestScheduling = SystemDigestScheduler(), now: @escaping () -> Date = { .now }) {
        self.defaults = defaults; self.scheduler = scheduler; self.now = now
        plannedDates = defaults.array(forKey: "digestPlannedDates")?.compactMap { $0 as? Date } ?? []
        pastPlannedDates = defaults.array(forKey: "digestPastPlannedDates")?.compactMap { $0 as? Date } ?? []
        if let data = defaults.data(forKey: "digestPreferencesV1") {
            do {
                let value = try JSONDecoder().decode(DigestPreferences.self, from: data)
                preferences = value.isValid ? value : DigestPreferences()
            } catch { preferences = DigestPreferences() }
        } else { preferences = DigestPreferences() }
    }
    func updateInventory(_ items: [WidgetItem]) { self.items = items; reschedule() }
    func configure(_ value: DigestPreferences) async {
        guard value.isValid else { message = "Choose a valid time and a lead time of 1–3 days."; return }
        let shouldRequest = value.enabled && !preferences.enabled
        preferences = value
        do { defaults.set(try JSONEncoder().encode(value), forKey: "digestPreferencesV1") }
        catch { message = error.localizedDescription }
        if shouldRequest {
            permission = await scheduler.permission()
            if permission == .notDetermined && preferences.enabled {
                do { _ = try await scheduler.requestPermission() }
                catch { message = error.localizedDescription }
            }
        }
        reschedule()
    }
    func requestPermissionOnDemand() async {
        guard await scheduler.permission() == .notDetermined else { reschedule(); return }
        do { _ = try await scheduler.requestPermission() }
        catch { message = error.localizedDescription }
        reschedule()
    }
    func refresh() { reschedule() }
    private func reschedule() {
        let instant = now()
        pastPlannedDates.append(contentsOf: plannedDates.filter { $0 <= instant })
        pastPlannedDates = Array(Set(pastPlannedDates)).filter { $0 > instant.addingTimeInterval(-14 * 86400) }
        defaults.set(pastPlannedDates, forKey: "digestPastPlannedDates")
        revision += 1; let current = revision
        task?.cancel()
        task = Task { [weak self] in
            guard let self else { return }
            let status = await scheduler.permission()
            guard !Task.isCancelled, revision == current else { return }
            permission = status
            let plans = status == .allowed ? DigestPlanner.plans(items: items, preferences: preferences, now: now()).filter { plan in
                !pastPlannedDates.contains { Calendar.current.isDate($0, inSameDayAs: plan.fireDate) }
            } : []
            // Conservative quiet ledger: a passed planned time is not rescheduled
            // on the same local day, even if the user changes reminder time.
            plannedDates = plans.map(\.fireDate)
            defaults.set(plannedDates, forKey: "digestPlannedDates")
            do {
                try await scheduler.replace(plans)
                guard revision == current else { return }
                scheduledCount = plans.count; message = nil
            } catch { if revision == current { message = error.localizedDescription } }
        }
    }
    func waitUntilIdle() async { if let task { await task.value } }
}
