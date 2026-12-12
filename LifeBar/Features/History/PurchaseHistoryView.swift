import SwiftUI
import SwiftData

@MainActor
struct PurchaseHistoryView: View {
    @Environment(\.modelContext) private var context
    @Query private var workspaces: [HouseholdWorkspace]
    @State private var month = Date()
    @State private var yearly = false
    @State private var state: [String: Any] = [:]
    @State private var summary: [String: Any] = [:]
    @State private var duplicates: [[String: Any]] = []
    @State private var comparisons: [[String: Any]] = []
    @State private var comparisonNotice: String?
    @State private var error: String?
    @State private var editor: HouseholdEntryDraft?
    private var records: [[String: Any]] { Array((state["purchases"] as? [[String: Any]] ?? []).reversed()) }
    private var period: String {
        let formatter = DateFormatter(); formatter.dateFormat = yearly ? "yyyy" : "yyyy-MM"
        return formatter.string(from: month)
    }
    var body: some View {
        List {
            Section {
                DatePicker("Reporting date", selection: $month, displayedComponents: .date)
                Toggle("Whole year", isOn: $yearly)
                Text("Actual recorded item totals only. Unknown dates or amounts are excluded; currencies are kept separate.")
                    .font(.footnote).foregroundStyle(.secondary)
                ForEach((summary["totals"] as? [String: NSNumber] ?? [:]).keys.sorted(), id: \.self) { currency in
                    if let total = (summary["totals"] as? [String: NSNumber])?[currency] {
                        LabeledContent(currency, value: RecordedMoney.display(total.int64Value, currency: currency))
                    }
                }
                if let excluded = summary["excluded"] as? [[String: Any]], !excluded.isEmpty {
                    Text("\(excluded.count) records lack a date, amount or currency and are not in these totals.")
                        .font(.footnote)
                }
            } header: { Text("Recorded purchases · \(period)") }
            if !duplicates.isEmpty {
                Section("Possible duplicates — choose the record to keep") {
                    ForEach(duplicates.indices, id: \.self) { index in
                        let pair = duplicates[index]
                        if let keep = pair["keepID"] as? String, let remove = pair["duplicateID"] as? String {
                            VStack(alignment: .leading) {
                                Text(recordTitle(keep)); Text(recordTitle(remove)).foregroundStyle(.secondary)
                                Button("Keep first record and merge duplicate") { merge(keep, remove) }
                            }
                        }
                    }
                }
            }
            if let comparisonNotice {
                Section("Strict same-product price history") {
                    Text(comparisonNotice)
                    ForEach(comparisons.indices, id: \.self) { index in
                        let item = comparisons[index]
                        if let amount = item["unitPriceMinor"] as? NSNumber, let currency = item["currency"] as? String {
                            LabeledContent(item["merchant"] as? String ?? "Store unknown", value: RecordedMoney.display(amount.int64Value, currency: currency))
                            Text(item["purchasedAt"] as? String ?? "Date unknown").font(.caption)
                        }
                    }
                }
            }
            Section("All purchase records") {
                ForEach(records.indices, id: \.self) { index in
                    let item = records[index]
                    Button { edit(item) } label: {
                        VStack(alignment: .leading) {
                            Text(item["name"] as? String ?? "Purchase")
                            Text(recordTitle(item["id"] as? String ?? "")).font(.caption).foregroundStyle(.secondary)
                            Text(item["purchasedAt"] as? String ?? "Purchase date unknown").font(.caption).foregroundStyle(.secondary)
                        }
                    }.buttonStyle(.plain)
                    .contextMenu {
                        Button("Edit") { edit(item) }
                        Button("Compare exact product") { compare(item) }
                        Button("Delete", role: .destructive) { remove(item) }
                    }
                }
            }
        }
        .navigationTitle("Purchase history")
        .toolbar { Button("Undo", systemImage: "arrow.uturn.backward") { act { _ = try operations.undo() } } }
        .onAppear(perform: reload)
        .onChange(of: workspaces.first?.payload) { _, _ in reload() }
        .onChange(of: month) { _, _ in reload() }
        .onChange(of: yearly) { _, _ in reload() }
        .sheet(item: $editor) { draft in
            HouseholdEntryEditor(draft: draft) { updated in
                _ = try operations.executeHousehold(text: "", requestID: updated.id, commands: [updated.command()], expectedRevision: updated.revision)
                reload()
            }
        }
        .alert("Could not complete this change", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "Your data is unchanged.") }
    }
    private var operations: ItemOperations { ItemOperations(container: context.container) }
    private func reload() {
        do {
            state = try operations.householdState()
            summary = try operations.householdReport("purchaseSummary", arguments: [period, TimeZone.current.identifier])
            duplicates = try operations.householdReport("duplicatePurchases", arguments: [])["pairs"] as? [[String: Any]] ?? []
        } catch { self.error = error.localizedDescription }
    }
    private func recordTitle(_ id: String) -> String {
        guard let record = records.first(where: { $0["id"] as? String == id }) else { return "Purchase" }
        var parts = [record["name"] as? String ?? "Purchase", record["merchant"] as? String ?? "Store unknown"]
        if let amount = record["totalMinor"] as? NSNumber, let currency = record["currency"] as? String { parts.append(RecordedMoney.display(amount.int64Value, currency: currency)) }
        return parts.joined(separator: " · ")
    }
    private func edit(_ item: [String: Any]) {
        act {
            var selected = state; selected["selectedListID"] = item["listID"]
            guard let list = ShoppingListProjection.read(try HouseholdVoiceRuntime.data(selected)), list.canEdit,
                  let row = list.purchases.first(where: { $0.id == item["id"] as? String }) else { throw ItemOperations.Failure.invalidInput }
            editor = HouseholdEntryDraft(list: list, row: row, isPurchase: true)
        }
    }
    private func remove(_ item: [String: Any]) {
        act { _ = try operations.executeHousehold(text: "", requestID: UUID(), commands: [["kind": "REMOVE", "targetID": item["id"] ?? NSNull(), "listID": item["listID"] ?? NSNull()]], expectedRevision: state["revision"] as? Int) }
    }
    private func merge(_ keep: String, _ remove: String) {
        act { _ = try operations.executeHousehold(text: "", requestID: UUID(), commands: [["kind": "MERGE_PURCHASE", "targetID": keep, "sourceID": remove, "confirmed": true]], expectedRevision: state["revision"] as? Int) }
    }
    private func compare(_ item: [String: Any]) {
        act {
            let result = try operations.householdReport("priceComparisons", arguments: [item["id"] ?? ""])
            comparisons = result["rows"] as? [[String: Any]] ?? []
            comparisonNotice = result["eligible"] as? Bool == true ? "Only identical name, brand, specification, unit and currency with recorded unit price/date are compared." : "Brand, specification, unit, currency, price or date is unknown. No comparison is assumed."
        }
    }
    private func act(_ action: () throws -> Void) { do { try action(); reload() } catch { self.error = error.localizedDescription } }
}
