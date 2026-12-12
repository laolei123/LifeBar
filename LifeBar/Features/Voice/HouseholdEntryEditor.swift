import SwiftUI

@MainActor
struct HouseholdEntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var draft: HouseholdEntryDraft
    let save: @MainActor (HouseholdEntryDraft) throws -> Void
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $draft.name)
                TextField("Quantity (optional)", text: $draft.quantity).keyboardType(.decimalPad)
                TextField("Unit (optional)", text: $draft.unit)
                TextField("Brand (optional)", text: $draft.brand)
                TextField("Size / specification (optional)", text: $draft.size)
                TextField("Storage location (optional)", text: $draft.location)
                if draft.isInventory {
                    Picker("Last recorded stock state", selection: $draft.stock) {
                        Text("Unknown").tag("unknown"); Text("Present").tag("present"); Text("Low").tag("low"); Text("Out").tag("out")
                    }
                    Toggle("I have checked this stock now", isOn: $draft.confirmStock)
                    Text("Older observations are not proof of current stock.").font(.footnote).foregroundStyle(.secondary)
                }
                if let evidence = draft.sourceEvidence { Section("Original import evidence") { Text(evidence).font(.caption) } }
                if draft.isPurchase {
                    TextField("Store (optional)", text: $draft.merchant)
                    Picker("Currency for recorded prices", selection: $draft.currency) { ForEach(RecordedMoney.currencies, id: \.self) { Text($0).tag($0) } }
                    TextField("Unit price (optional)", text: $draft.unitPrice).keyboardType(.decimalPad)
                    TextField("Total paid for this item (optional)", text: $draft.total).keyboardType(.decimalPad)
                    Toggle("Record purchase date", isOn: $draft.hasPurchaseDate)
                    if draft.hasPurchaseDate { DatePicker("Purchased", selection: $draft.purchaseDate, in: ...Date.now, displayedComponents: .date) }
                    Text("This records a purchase only. Your current stock and LifeBars stay separate.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(draft.isInventory ? "Inventory record" : draft.isPurchase ? "Purchase record" : "Shopping item")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { do { try save(draft); dismiss() } catch { self.error = error.localizedDescription } }
                        .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert("Could not save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "Your changes are still here. Try again.") }
        }
    }
}
