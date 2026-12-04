import SwiftUI

@MainActor
struct ReviewRowEditor: View {
    @State private var row: ReviewItem
    let duplicate: Bool
    let save: (ReviewItem) -> Void
    init(row: ReviewItem, duplicate: Bool, save: @escaping (ReviewItem) -> Void) {
        _row = State(initialValue: row); self.duplicate = duplicate; self.save = save
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if row.source.needsReview {
                Label("Review needed: \(row.source.uncertainFields.joined(separator: ", "))", systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange)
            }
            if duplicate { Label("Possible duplicate · kept as a separate batch", systemImage: "square.on.square").font(.caption).foregroundStyle(.orange) }
            TextField("Item name", text: $row.source.name)
            HStack {
                Text("Quantity")
                TextField("Quantity", value: $row.source.quantity, format: .number).keyboardType(.decimalPad)
            }
            Picker("Category", selection: $row.source.category) {
                ForEach(ItemCategory.allCases) { Text($0.displayName).tag($0) }
            }
            Picker("Storage", selection: $row.source.storageLocation) {
                ForEach(StorageLocation.allCases) { Text($0.rawValue).tag($0) }
            }
            HStack {
                Text("Batch value (USD)")
                if let price = row.source.priceUSD {
                    TextField("Value", value: Binding(get: { row.source.priceUSD ?? price }, set: { row.source.priceUSD = $0 }), format: .number).keyboardType(.decimalPad)
                } else { Button("Set value") { row.source.priceUSD = 0 } }
            }
            Text("Source: \(row.source.dateSource.rawValue)").font(.caption.monospaced())
            if let evidence = row.source.dateEvidence { Text("Date text: \(evidence)").font(.caption).foregroundStyle(.secondary) }
            if let purchase = row.source.purchaseDate { Text("Purchase date: \(purchase) · not an expiry").font(.caption) }
            Text("Tracking time zone: \(row.timezone)").font(.caption).foregroundStyle(.secondary)
            DatePicker("Tracking interval start", selection: $row.startDate, displayedComponents: [.date, .hourAndMinute])
            if let end = row.trackingEnd {
                DatePicker("Tracking end", selection: Binding(get: { row.trackingEnd ?? end }, set: { row.trackingEnd = $0 }), displayedComponents: [.date, .hourAndMinute])
            } else {
                Button("Choose a tracking end date") { row.trackingEnd = .now.addingDays(1) }
                Text("No expiry was inferred. Choose a date to track before confirming.").font(.caption).foregroundStyle(.orange)
            }
            if !row.isValid { Text("Name, positive quantity and end after start are required.").font(.caption).foregroundStyle(.red) }
        }
        .themeCard()
        .environment(\.timeZone, TimeZone(identifier: row.timezone) ?? .current)
        .disabled(row.committed)
        .onChange(of: row.source) { _, _ in save(row) }
        .onChange(of: row.startDate) { _, _ in save(row) }
        .onChange(of: row.trackingEnd) { _, _ in save(row) }
    }
}
