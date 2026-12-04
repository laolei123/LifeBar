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
            )) { Button("OK") { errorMessage = nil } }
            message: { Text(errorMessage ?? "Please try again.") }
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
                Image(systemName: "refrigerator.fill")
                    .foregroundStyle(.secondary)
                Text("Exploring Sample Fridge")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("Clear & Start") {
                    withAnimation(.snappy) {
                        do { try SampleFridgeSeeder.clearSamples(in: modelContext) }
                        catch { errorMessage = error.localizedDescription }
                    }
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
            }
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .transition(.move(edge: .top).combined(with: .opacity))
            .alert("Could not clear samples", isPresented: Binding(
                get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
            )) { Button("OK") { errorMessage = nil } }
            message: { Text(errorMessage ?? "Please try again.") }
        }
    }
}

// MARK: - Temporary Phase 1 views

@MainActor
private struct Phase1DebugDashboard: View {
    @Environment(\.modelContext) private var modelContext
    @State private var errorMessage: String?
    @Query(filter: TrackedItem.activePredicate) private var activeItems: [TrackedItem]

    var body: some View {
        NavigationStack {
            List {
                Section { SampleFridgeBanner() }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())

                Section("Active (most urgent first)") {
                    TimelineView(.periodic(from: .now, by: 60)) { timeline in
                    ForEach(activeItems.sortedByUrgency(at: timeline.date)) { item in
                        HStack(spacing: 12) {
                            Image(systemName: IconCatalog.symbolName(for: item.icon, category: item.category))
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).font(.body.weight(.medium))
                                Text("\(item.category.displayName) · \(item.remainingLabel(at: timeline.date)) · \(item.lifeBarStatus(at: timeline.date).rawValue)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(item.hpPercentage(at: timeline.date), format: .percent.precision(.fractionLength(0)))
                                .font(.callout.monospacedDigit())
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
            .alert("Could not undo", isPresented: Binding(
                get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
            )) { Button("OK") { errorMessage = nil } }
            message: { Text(errorMessage ?? "Please try again.") }
        }
    }
}

#Preview {
    RootView()
        .modelContainer(SharedModelContainer.inMemory(seedSamples: true))
}
