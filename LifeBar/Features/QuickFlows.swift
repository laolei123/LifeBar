import SwiftUI

@MainActor
struct PresetScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(InventoryViewModel.self) private var store
    @Environment(ThemeManager.self) private var theme
    @State private var search = ""
    @State private var lastAdded: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("One tap adds a new batch with an estimated date. Edit it to match the product label.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let lastAdded { Text("Added \(lastAdded). Undo is available below.").foregroundStyle(.green) }
                }
                ForEach(PresetCatalog.all.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }) { preset in
                    Button {
                        let snapshot = ItemSnapshot(preset.makeItem())
                        if store.perform(.add(snapshot), message: "Added \(preset.name)") {
                            theme.feedback(); lastAdded = preset.name
                        }
                    } label: {
                        HStack {
                            Image(systemName: IconCatalog.symbolName(for: preset.icon, category: preset.category))
                                .frame(width: 28)
                            VStack(alignment: .leading) {
                                Text(preset.name)
                                Text(preset.lifespanLabel).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "plus.circle.fill")
                        }.padding(.vertical, 6)
                    }.buttonStyle(.plain)
                    .accessibilityLabel("Add \(preset.name), \(preset.lifespanLabel)")
                }
            }
            .searchable(text: $search, prompt: "Search 44 presets")
            .navigationTitle("Quick presets")
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

@MainActor
struct CheckInScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(InventoryViewModel.self) private var store
    @Environment(ThemeManager.self) private var theme
    @State private var reviewed: Set<UUID> = []
    private var pending: [ItemSnapshot] {
        InventoryFilter().apply(to: store.items, at: .now).filter { !reviewed.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if let item = pending.first {
                    Text("A fresh look at your shelf").font(.title2.weight(.semibold))
                    Text("\(pending.count) left to check").foregroundStyle(.secondary)
                    VStack(spacing: 16) {
                        Text(item.name).font(.title.bold())
                        Text("\(item.location.rawValue) · Batch \(item.id.uuidString.prefix(4))")
                        LifeBarGauge(percentage: item.progress(at: .now), frozen: item.isFrozen)
                        Text(item.remaining(at: .now))
                        Text(item.dateBadge).font(.caption).foregroundStyle(.secondary)
                    }.themeCard()
                    Button("Still here") {
                        // Query records the check-in without resetting dates or claiming safety.
                        if store.perform(.query, message: "Checked · dates unchanged") {
                            reviewed.insert(item.id); theme.feedback()
                        }
                    }.buttonStyle(.borderedProminent)
                    HStack {
                        Button("Consumed") { resolve(item, discard: false) }.buttonStyle(.bordered)
                        Button("Discarded", role: .destructive) { resolve(item, discard: true) }.buttonStyle(.bordered)
                    }
                    Text("Still here keeps the original dates. Check labels and condition separately.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    ContentUnavailableView("Check-in complete", systemImage: "checkmark.seal",
                        description: Text("Your shelf is up to date. You can undo the last action below."))
                }
            }
            .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Quick Check-in")
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    private func resolve(_ item: ItemSnapshot, discard: Bool) {
        if store.perform(discard ? .discard(item.id) : .consume(item.id),
                         message: discard ? "Marked discarded" : "Marked consumed") {
            theme.feedback()
        }
    }
}

struct Phase3Placeholder: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let symbol: String
    let detail: String
    var body: some View {
        NavigationStack {
            ContentUnavailableView("Coming in Phase 3", systemImage: symbol, description: Text(detail))
                .navigationTitle(title).toolbar { Button("Done") { dismiss() } }
        }
    }
}

@MainActor
struct SettingsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeManager.self) private var theme
    @Environment(InventoryViewModel.self) private var store
    @State private var confirmReset = false
    var body: some View {
        @Bindable var settings = theme
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $settings.theme) {
                        ForEach(AppTheme.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Toggle("Subtle haptics", isOn: $settings.hapticsEnabled)
                    Text("Both themes share your items, actions and history.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Sample shelf") {
                    Button("Seed / Reset Sample Data") { confirmReset = true }
                    Text("Replaces sample batches only. Your own items are kept.").font(.caption).foregroundStyle(.secondary)
                }
                Section("LifeBar Pro") {
                    Label("Pro Subscription · Coming later", systemImage: "sparkles")
                    Text("No purchase is available in this version.").font(.caption).foregroundStyle(.secondary)
                }
                Section("About") {
                    Text("LifeBar · Phase 2")
                    Text("Local-first. No account needed.").foregroundStyle(.secondary)
                    Text("Recorded values use USD. Dates are reminders, not safety assessments.").font(.caption)
                }
            }
            .navigationTitle("Settings")
            .toolbar { Button("Done") { dismiss() } }
            .confirmationDialog("Replace sample items and their sample history?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset samples", role: .destructive) { store.resetSamples(); theme.feedback() }
                Button("Cancel", role: .cancel) { }
            }
        }
    }
}
