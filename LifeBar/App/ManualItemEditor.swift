import SwiftUI

@MainActor
struct ManualItemEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var draft: ManualItemDraft
    let isNew: Bool
    let save: @MainActor (ManualItemDraft) throws -> Void
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $draft.name)
                Picker("LifeBar", selection: $draft.type) {
                    Text("Choose later").tag(Optional<PrimaryLifecycleType>.none)
                    ForEach(PrimaryLifecycleType.allCases) { Text($0.title).tag(Optional($0)) }
                }
                Picker("Timing", selection: $draft.timing) {
                    ForEach(ManualTiming.allCases) { Text($0.title).tag($0) }
                }
                if draft.timing != .unknown {
                    DatePicker(draft.timing == .estimatedWindow ? "Earliest" : "Date", selection: $draft.date, displayedComponents: .date)
                }
                if draft.timing == .estimatedWindow {
                    DatePicker("Latest", selection: $draft.latest, in: draft.date..., displayedComponents: .date)
                }
                if draft.type == .cycle {
                    Toggle("Repeat after completion", isOn: $draft.intervalEnabled)
                    if draft.intervalEnabled { Stepper("Every \(draft.intervalDays) days", value: $draft.intervalDays, in: 1...36_500) }
                    Toggle("Estimate from past completions", isOn: $draft.historyEstimates)
                }
                if !draft.recordedDates.isEmpty {
                    Section("Original recorded dates") {
                        ForEach(draft.recordedDates) { date in
                            LabeledContent(date.label.rawValue, value: date.rawText ?? date.dateOnly.map {
                                String(format: "%04d-%02d-%02d", $0.year, $0.month, $0.day)
                            } ?? date.timestamp?.formatted(date: .abbreviated, time: .omitted) ?? "Needs confirmation")
                        }
                    }
                }
                Section {
                    Text("Product dates stay preserved. Your date, estimates, and reminders are labeled separately. You can save without a date.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .onChange(of: draft.date) { _, value in if draft.latest < value { draft.latest = value } }
            .navigationTitle(isNew ? "Add a LifeBar" : "Edit LifeBar")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do { try save(draft); dismiss() } catch { self.error = error.localizedDescription }
                    }.disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert("Could not save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "Try again.") }
        }
    }
}
