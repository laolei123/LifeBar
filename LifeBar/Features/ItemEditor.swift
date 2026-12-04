import SwiftUI

@MainActor
struct ItemEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(InventoryViewModel.self) private var store
    @Environment(ThemeManager.self) private var theme
    @State private var draft: ItemSnapshot
    private let isNew: Bool

    init(item: ItemSnapshot? = nil) {
        isNew = item == nil
        _draft = State(initialValue: item ?? ItemSnapshot(TrackedItem(name: "", category: .food,
            icon: "food", lifespanDays: 7)))
    }

    private var valid: Bool {
        !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        draft.quantity.isFinite && draft.quantity > 0 && draft.estimatedPrice.isFinite &&
        draft.estimatedPrice >= 0 && draft.expiryDate > draft.createdAt && draft.cycleDays > 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Item") {
                    TextField("Name", text: $draft.name)
                    Picker("Category", selection: $draft.categoryRaw) {
                        ForEach(ItemCategory.allCases) { Text($0.displayName).tag($0.rawValue) }
                    }
                    HStack {
                        Text("Quantity")
                        TextField("Quantity", value: $draft.quantity, format: .number)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("Batch value (USD)")
                        TextField("Price", value: $draft.estimatedPrice, format: .number.precision(.fractionLength(0...2)))
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                    Picker("Storage", selection: $draft.storageLocationRaw) {
                        ForEach(StorageLocation.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    Text("Each add creates a separate batch. Value is the total for this batch, not a per-unit price.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Dates & countdown") {
                    Picker("Life bar", selection: $draft.lifeBarTypeRaw) {
                        Text("Expiry-based").tag(LifeBarType.expiry.rawValue)
                        Text("Cycle-based").tag(LifeBarType.cycle.rawValue)
                    }.disabled(draft.isFrozen)
                    if draft.lifeBarType == .expiry {
                        Picker("Date source", selection: $draft.dateBasisRaw) {
                            ForEach(DateBasis.allCases) { Text($0.rawValue).tag($0.rawValue) }
                        }
                    }
                    DatePicker("Interval start", selection: $draft.createdAt, displayedComponents: [.date, .hourAndMinute])
                        .disabled(draft.isFrozen)
                    DatePicker(draft.lifeBarType == .cycle ? "Cycle due" : "Expiry", selection: $draft.expiryDate,
                               displayedComponents: [.date, .hourAndMinute]).disabled(draft.isFrozen)
                    Stepper("Reset interval: \(draft.cycleDays) days", value: $draft.cycleDays, in: 1...3650)
                    Text("Estimated dates are reminders. Reaching 0% never deletes an item or establishes food spoilage.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if isNew {
                    Section("Unopened") {
                        Toggle("Starts unopened", isOn: $draft.isUnopened)
                        if draft.isUnopened {
                            Stepper("Once open: \(draft.openedLifespanDays ?? 5) days", value: Binding(
                                get: { draft.openedLifespanDays ?? 5 }, set: { draft.openedLifespanDays = $0 }
                            ), in: 1...3650)
                        }
                    }
                } else {
                    Section("Quick actions · saved immediately") {
                        if draft.lifeBarType == .expiry {
                            Toggle("Frozen", isOn: Binding(get: { current.isFrozen }, set: { _ in
                                if store.freeze(current) { refreshDraft(); theme.feedback() }
                            }))
                            .disabled(!current.isFrozen && current.expiryDate <= .now)
                        }
                        if current.isUnopened {
                            Button("Mark opened", systemImage: "seal") {
                                if store.open(current) { refreshDraft(); theme.feedback() }
                            }.disabled(current.isFrozen || current.expiryDate <= .now)
                        }
                        if draft.lifeBarType == .cycle {
                            Button("Reset cycle", systemImage: "arrow.clockwise") {
                                if store.perform(.reset(draft.id), message: "Cycle reset") { refreshDraft(); theme.feedback() }
                            }
                        }
                        Button("Consume", systemImage: "checkmark.circle") { resolve(discard: false) }
                        Button(role: .destructive) { resolve(discard: true) } label: { Label("Discard", systemImage: "trash") }
                        Text("Quick actions apply to saved data. Save field edits first; Undo is available below.")
                            .font(.caption).foregroundStyle(.secondary)
                    }.disabled(draft != current)
                }
                if !valid { Text("Enter a name, positive quantity, nonnegative value, and an end date after the start.").foregroundStyle(.red) }
            }
            .navigationTitle(isNew ? "Add item" : "Edit item")
            .onChange(of: store.items) { old, new in
                guard !isNew else { return }
                guard let latest = new.first(where: { $0.id == draft.id }) else { dismiss(); return }
                if latest != old.first(where: { $0.id == draft.id }) { draft = latest }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(!valid)
                }
            }
        }
    }

    private var current: ItemSnapshot { store.items.first { $0.id == draft.id } ?? draft }
    private func refreshDraft() { draft = current }
    private func save() {
        draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if draft.isUnopened && draft.openedLifespanDays == nil { draft.openedLifespanDays = 5 }
        if !draft.isUnopened && isNew { draft.openedLifespanDays = nil }
        if store.perform(isNew ? .add(draft) : .update(draft), message: isNew ? "Item added" : "Item updated") {
            theme.feedback(); dismiss()
        }
    }
    private func resolve(discard: Bool) {
        if store.perform(discard ? .discard(draft.id) : .consume(draft.id),
                         message: discard ? "Marked discarded" : "Marked consumed") {
            theme.feedback(); dismiss()
        }
    }
}
