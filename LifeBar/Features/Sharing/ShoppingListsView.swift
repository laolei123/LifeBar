import SwiftUI
import SwiftData

@MainActor
struct ShoppingListsView: View {
    @Environment(\.modelContext) private var context
    @Query private var workspaces: [HouseholdWorkspace]
    @State private var lists: [[String: Any]] = []
    @State private var name = ""
    @State private var error: String?
    var body: some View {
        List {
            ForEach(lists.indices, id: \.self) { index in
                let list = lists[index]
                VStack(alignment: .leading) {
                    Button((list["name"] as? String ?? "List") + ((list["archived"] as? Bool == true) ? " (archived)" : "")) { execute(["kind": list["archived"] as? Bool == true ? "UNARCHIVE_LIST" : "SELECT_LIST", "listID": list["id"] ?? ""]) }
                    if list["archived"] as? Bool != true { Button("Archive locally") { execute(["kind": "ARCHIVE_LIST", "listID": list["id"] ?? ""]) }.font(.caption) }
                }
            }
            Text("Archiving preserves purchase history and can be undone. Revoke any web links separately before archiving if you want to end shared access.").font(.footnote)
            Section("Create a list") {
                TextField("List name", text: $name)
                Button("Create") { if execute(["kind": "CREATE_LIST", "name": name]) { name = "" } }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Section("Rename the selected list") {
                Button("Rename selected list using this name") { execute(["kind": "RENAME_LIST", "name": name]) }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let error { Text(error) }
        }.navigationTitle("Shopping lists").toolbar { Button("Undo") { do { _ = try operations.undo(); reload() } catch { self.error = error.localizedDescription } } }.onAppear(perform: reload).onChange(of: workspaces.first?.payload) { _, _ in reload() }
    }
    private var operations: ItemOperations { ItemOperations(container: context.container) }
    private func reload() { do { lists = try operations.householdState()["lists"] as? [[String: Any]] ?? [] } catch { self.error = error.localizedDescription } }
    @discardableResult
    private func execute(_ command: [String: Any]) -> Bool { do { _ = try operations.executeHousehold(text: "", requestID: UUID(), commands: [command]); reload(); return true } catch { self.error = error.localizedDescription; return false } }
}
