import SwiftUI

@MainActor
struct HistoryScreen: View {
    @Environment(InventoryViewModel.self) private var store
    @Environment(ThemeManager.self) private var theme
    let now: Date
    @State private var month = Date.now
    @State private var status = "All"

    private var entries: [HistoryRecord] {
        let interval = Calendar.current.dateInterval(of: .month, for: month)
        return store.history.filter { record in
            let item = record.item
            guard item.status != .active, let date = item.resolvedAt, let interval else { return false }
            return date >= interval.start && date < interval.end &&
                (status == "All" || (status == "Consumed" ? item.status == .consumed : item.status == .discarded))
        }.sorted { ($0.item.resolvedAt ?? .distantPast) > ($1.item.resolvedAt ?? .distantPast) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Button("Previous month", systemImage: "chevron.left") { moveMonth(-1) }.labelStyle(.iconOnly)
                        Spacer()
                        Text(month, format: .dateTime.month(.wide).year()).font(.headline)
                        Spacer()
                        Button("Next month", systemImage: "chevron.right") { moveMonth(1) }.labelStyle(.iconOnly)
                    }.buttonStyle(.borderless)
                    let summary = MonthlyValueSummary(items: store.history.map(\.item), month: month)
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Utilized value", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        Text(summary.utilized, format: .currency(code: "USD")).font(.title2.bold())
                        Label("Recorded waste", systemImage: "leaf.arrow.triangle.circlepath").foregroundStyle(.secondary)
                        Text(summary.waste, format: .currency(code: "USD")).font(.title2.bold())
                        Text("Recorded batch values, not cash savings. Samples are excluded.")
                            .font(.caption).foregroundStyle(.secondary)
                    }.themeCard()
                    Picker("History filter", selection: $status) {
                        Text("All").tag("All")
                        Text("Consumed").tag("Consumed")
                        Text("Discarded").tag("Discarded")
                    }.pickerStyle(.segmented)
                }.listRowSeparator(.hidden).listRowBackground(Color.clear)
                if entries.isEmpty {
                    ContentUnavailableView("A quiet chapter", systemImage: "clock",
                        description: Text("Consumed and discarded batches for this month will appear here."))
                        .listRowBackground(Color.clear)
                }
                ForEach(entries) { record in
                    let item = record.item
                    if item.status == .discarded {
                        TombstoneHistoryRow(item: item)
                            .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(item.name, systemImage: "checkmark.circle.fill").font(.headline)
                            Text("Consumed · Qty \(item.quantity.formatted())")
                            if let date = item.resolvedAt { Text(date, format: .dateTime.month().day().year()).font(.caption) }
                            Text(item.estimatedPrice, format: .currency(code: "USD")).foregroundStyle(.secondary)
                            if item.isSample { Text("Sample").font(.caption) }
                            if item.lifeBarType == .cycle,
                               let current = store.items.first(where: { $0.id == item.id }), current.status != .active {
                                Button("Start next cycle", systemImage: "arrow.clockwise") {
                                    if store.perform(.reset(item.id), message: "Cycle reset") { theme.feedback() }
                                }
                            }
                        }.themeCard().listRowBackground(Color.clear).listRowSeparator(.hidden)
                    }
                }
            }
            .listStyle(.plain).background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("History")
            .onAppear { if month > now { month = now } }
        }
    }

    private func moveMonth(_ delta: Int) {
        if let first = Calendar.current.dateInterval(of: .month, for: month)?.start,
           let next = Calendar.current.date(byAdding: .month, value: delta, to: first) { month = next }
    }
}

/// Self-contained, fixed-width artwork: no controls or UI state are exported.
struct TombstoneCard: View {
    let content: TombstoneContent
    let pixel: Bool
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: pixel ? "gamecontroller.fill" : "leaf.fill").font(.largeTitle)
            Text(pixel ? "GAME OVER · SHELF EDITION" : "In shelf memory").font(.caption.bold())
            Text(content.name).font(.title2.bold()).multilineTextAlignment(.center)
            Text(content.epitaph).font(.subheadline).multilineTextAlignment(.center)
            if let date = content.date { Text(date, format: .dateTime.month(.abbreviated).day().year()).font(.caption) }
            Text("LifeBar · A fresh start awaits").font(.caption2)
        }
        .fontDesign(pixel ? .monospaced : .default)
        .padding(24).frame(maxWidth: .infinity)
        .foregroundStyle(Color(red: 0.2, green: 0.22, blue: 0.3))
        .background(Color(red: 0.94, green: 0.94, blue: 0.88),
                    in: RoundedRectangle(cornerRadius: pixel ? 2 : 24))
        .overlay {
            RoundedRectangle(cornerRadius: pixel ? 2 : 24)
                .strokeBorder(Color(red: 0.35, green: 0.3, blue: 0.5), lineWidth: pixel ? 3 : 1)
        }
    }
}

@MainActor
private struct TombstoneHistoryRow: View {
    @Environment(ThemeManager.self) private var theme
    let item: ItemSnapshot
    @State private var shareImage: Image?
    @State private var renderFailed = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TombstoneCard(content: TombstoneContent(item: item), pixel: theme.isPixel)
            HStack {
                Text(item.isSample ? "Discarded · Sample" : "Discarded · Recorded waste").font(.caption)
                Spacer()
                if let shareImage {
                    ShareLink(item: shareImage, preview: SharePreview("In shelf memory: \(item.name)", image: shareImage)) {
                        Label("Share card", systemImage: "square.and.arrow.up")
                    }.font(.subheadline)
                } else {
                    Button(renderFailed ? "Retry share preview" : "Prepare share preview") { render() }
                        .font(.caption)
                }
            }
        }
        .task(id: theme.theme) { render() }
    }

    private func render() {
        shareImage = nil
        let renderer = ImageRenderer(content: TombstoneCard(content: TombstoneContent(item: item), pixel: theme.isPixel)
            .frame(width: 340).environment(\.dynamicTypeSize, .large))
        renderer.scale = 2
        if let image = renderer.uiImage { shareImage = Image(uiImage: image); renderFailed = false }
        else { renderFailed = true }
    }
}

#Preview("Tombstone · Minimalist") {
    TombstoneCard(content: TombstoneContent(item: ItemSnapshot(TrackedItem(name: "Forgotten spinach",
        category: .food, icon: "leafy", lifespanDays: 5))), pixel: false).padding()
}

#Preview("Tombstone · Retro Pixel") {
    TombstoneCard(content: TombstoneContent(item: ItemSnapshot(TrackedItem(name: "Forgotten spinach",
        category: .food, icon: "leafy", lifespanDays: 5))), pixel: true).padding()
}
