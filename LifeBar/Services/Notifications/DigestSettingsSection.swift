import SwiftUI
import UIKit

@MainActor
struct DigestSettingsSection: View {
    @Environment(NotificationManager.self) private var notifications
    var body: some View {
        Section("Daily digest") {
            Toggle("Daily check-in reminder", isOn: Binding(get: { notifications.preferences.enabled }, set: { enabled in
                var value = notifications.preferences; value.enabled = enabled
                Task { await notifications.configure(value) }
            }))
            DatePicker("Reminder time", selection: Binding(get: { time }, set: { date in
                var value = notifications.preferences
                value.hour = Calendar.current.component(.hour, from: date); value.minute = Calendar.current.component(.minute, from: date)
                Task { await notifications.configure(value) }
            }), displayedComponents: .hourAndMinute)
            Picker("Lead time", selection: Binding(get: { notifications.preferences.leadDays }, set: { days in
                var value = notifications.preferences; value.leadDays = days
                Task { await notifications.configure(value) }
            })) { ForEach(1...3, id: \.self) { Text("\($0) \($0 == 1 ? "day" : "days")").tag($0) } }
            if notifications.permission == .notDetermined && notifications.preferences.enabled {
                Button("Allow notifications") { Task { await notifications.requestPermissionOnDemand() } }
            }
            if notifications.permission == .denied {
                Text("Notifications are disabled in iOS Settings.").font(.caption).foregroundStyle(.secondary)
                Button("Open iOS notification settings") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                }
            } else {
                Text(notifications.preferences.enabled ? "\(notifications.scheduledCount) daily digests planned." : "Reminders are off.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("One digest per day only when real items need attention. Samples and paused items are excluded. Plans cover the next 7 days and refresh when you open LifeBar.")
                .font(.caption).foregroundStyle(.secondary)
            if let message = notifications.message { Text(message).font(.caption).foregroundStyle(.orange) }
        }.task { notifications.refresh() }
    }
    private var time: Date {
        Calendar.current.date(bySettingHour: notifications.preferences.hour, minute: notifications.preferences.minute, second: 0, of: .now) ?? .now
    }
}
