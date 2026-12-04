import SwiftUI

@MainActor
struct HistoryScreen: View {
    @Environment(InventoryViewModel.self) private var store
    @Environment(ThemeManager.self) private var theme
    let now: Date
    @State private var month = Date.now
    @State private var status = "All"
    @State private var sharePayload: ShareCardPayload?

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
                    Button("Share monthly receipt", systemImage: "receipt") {
                        sharePayload = .monthly(records: store.history, month: month)
                    }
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
                    VStack(alignment: .leading, spacing: 10) {
                        Label(item.name, systemImage: item.status == .consumed ? "checkmark.circle.fill" : "arrow.uturn.forward.circle")
                            .font(.headline)
                        Text("\(item.status == .consumed ? "Consumed" : "Discarded") · Qty \(item.quantity.formatted())")
                        if let date = item.resolvedAt { Text(date, format: .dateTime.month().day().year()).font(.caption) }
                        Text(item.estimatedPrice, format: .currency(code: "USD")).foregroundStyle(.secondary)
                        if item.isSample { Text("Sample").font(.caption) }
                        if let payload = ShareCardPayload.item(record) {
                            Button("Preview Fun Share Card", systemImage: "square.and.arrow.up") { sharePayload = payload }
                        }
                        if item.lifeBarType == .cycle,
                           let current = store.items.first(where: { $0.id == item.id }), current.status != .active {
                            Button("Start next cycle", systemImage: "arrow.clockwise") {
                                if store.perform(.reset(item.id), message: "Cycle reset") { theme.feedback() }
                            }
                        }
                    }.themeCard().listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain).background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("History")
            .onAppear { if month > now { month = now } }
            .sheet(item: $sharePayload) { ShareCardSheet(payload: $0, initialTheme: theme.theme) }
        }
    }

    private func moveMonth(_ delta: Int) {
        if let first = Calendar.current.dateInterval(of: .month, for: month)?.start,
           let next = Calendar.current.date(byAdding: .month, value: delta, to: first) { month = next }
    }
}
