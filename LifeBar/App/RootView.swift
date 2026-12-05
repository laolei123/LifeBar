//
//  RootView.swift
//  LifeBar
//
//  Minimal Phase 1 demo. Phase 2 themes and gestures are intentionally deferred.
//

import SwiftUI
import SwiftData

@MainActor
struct RootView: View {
    @Environment(\.modelContext) private var modelContext

    @State private var errorMessage: String?

    var body: some View {
        Phase1DebugDashboard()
            .task {
                do { try SampleFridgeSeeder.seedIfNeeded(in: modelContext) }
                catch { errorMessage = error.localizedDescription }
            }
            .alert("Could not load sample data", isPresented: Binding(
                get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
            )) { Button("OK") { errorMessage = nil } } message: { Text(errorMessage ?? "Please try again.") }
    }
}

// MARK: - Sample Fridge banner (reused by the real Dashboard in Phase 2)

@MainActor
struct SampleFridgeBanner: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage(DefaultsKey.isExploringSampleFridge, store: .appGroup)
    private var isExploring = false
    @State private var errorMessage: String?

    var body: some View {
        if isExploring {
            HStack(spacing: 12) {
                Image(systemName: "square.stack.3d.up")
                    .foregroundStyle(.secondary)
                Text("Exploring sample items")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("Clear & Start") {
                    do { try SampleFridgeSeeder.clearSamples(in: modelContext) }
                    catch { errorMessage = error.localizedDescription }
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
            }
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .alert("Could not clear samples", isPresented: Binding(
                get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
            )) { Button("OK") { errorMessage = nil } } message: { Text(errorMessage ?? "Please try again.") }
        }
    }
}

// MARK: - Temporary Phase 1 views

@MainActor
private struct Phase1DebugDashboard: View {
    @Environment(\.modelContext) private var modelContext
    @State private var errorMessage: String?
    @State private var itemName = ""
    @Query(filter: TrackedItem.activePredicate) private var activeItems: [TrackedItem]

    private func assessment(for item: TrackedItem, at date: Date) -> LifecycleAssessment? {
        do { return try item.assessment(at: date) } catch { return nil }
    }
    var body: some View {
        NavigationStack {
            List {
                Section { SampleFridgeBanner() }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())

                Section("Quick entry") {
                    TextField("Item name — everything else can wait", text: $itemName)
                    Button("Save item") {
                        do {
                            try ItemOperations(container: modelContext.container).execute(.add(ItemSnapshot(TrackedItem(name: itemName))))
                            itemName = ""
                        } catch { errorMessage = error.localizedDescription }
                    }.disabled(itemName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Section("Your items") {
                    TimelineView(.periodic(from: .now, by: 60)) { timeline in
                    ForEach(activeItems.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) { item in
                        HStack(spacing: 12) {
                            Image(systemName: IconCatalog.symbolName(for: item.icon, category: item.category))
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).font(.body.weight(.medium))
                                Text("\(item.category.displayName) · \(item.remainingLabel(at: timeline.date))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            // Numeric percentages are not required. Unknown values remain neutral.
                            if let assessment = assessment(for: item, at: timeline.date), let progress = assessment.progress,
                               progress.lower == progress.upper {
                                ProgressView(value: progress.lower)
                                    .opacity(assessment.verification == .verified ? 1 : 0.55)
                                    .frame(width: 48)
                                    .accessibilityLabel(assessment.message)
                            }
                        }
                    }
                    }
                }

                Section("Presets (\(PresetCatalog.all.count))") {
                    ForEach(PresetCatalog.all) { preset in
                        Label {
                            HStack {
                                Text(preset.name)
                                Spacer()
                                Text(preset.lifespanLabel).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: IconCatalog.symbolName(for: preset.icon, category: preset.category))
                        }
                    }
                }
            }
            .navigationTitle("LifeBar")
            .toolbar {
                Button("Undo", systemImage: "arrow.uturn.backward") {
                    do { try ItemOperations(container: modelContext.container).undo() }
                    catch { errorMessage = error.localizedDescription }
                }
            }
            .alert("Could not complete the action", isPresented: Binding(
                get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
            )) { Button("OK") { errorMessage = nil } } message: { Text(errorMessage ?? "Please try again.") }
        }
    }
}

#Preview {
    RootView()
        .modelContainer(SharedModelContainer.inMemory(seedSamples: true))
}
