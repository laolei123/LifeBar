import SwiftUI
import SwiftData

@MainActor
struct ShoppingSuggestionsView: View {
    @Environment(\.modelContext) private var context
    @Query private var workspaces: [HouseholdWorkspace]
    @State private var rows: [[String: Any]] = []
    @State private var error: String?
    var body: some View {
        List {
            Text("Optional ideas from your recorded household history. They do not confirm current stock or create purchases.")
                .font(.footnote).foregroundStyle(.secondary)
            if rows.isEmpty { Text("No suggestions from recorded history right now.") }
            ForEach(rows.indices, id: \.self) { index in
                let row = rows[index]
                VStack(alignment: .leading) {
                    Text((row["product"] as? [String: Any])?["name"] as? String ?? "Item").font(.headline)
                    Text(row["reason"] as? String ?? "").font(.caption)
                    HStack {
                        Button("Add to list") { apply(row, adopt: true) }
                        Button("Dismiss") { apply(row, adopt: false) }
                    }
                }
            }
        }
        .navigationTitle("Shopping suggestions")
        .toolbar { Button("Undo") { do { _ = try operations.undo(); reload() } catch { self.error = error.localizedDescription } } }
        .onAppear(perform: reload).onChange(of: workspaces.first?.payload) { _, _ in reload() }
        .alert("Could not update suggestions", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "Nothing changed.") }
    }
    private var operations: ItemOperations { ItemOperations(container: context.container) }
    private func reload() { do { rows = try operations.householdReport("suggestions", arguments: [])["rows"] as? [[String: Any]] ?? [] } catch { self.error = error.localizedDescription } }
    private func apply(_ row: [String: Any], adopt: Bool) {
        do {
            guard let key = row["key"] as? String, let product = row["product"] as? [String: Any] else { throw ItemOperations.Failure.invalidInput }
            var commands: [[String: Any]] = []
            if adopt { commands.append(["kind": "ADD", "product": product]) }
            commands.append(["kind": "DISMISS_SUGGESTION", "key": key])
            _ = try operations.executeHousehold(text: "", requestID: UUID(), commands: commands); reload()
        } catch { self.error = error.localizedDescription }
    }
}
