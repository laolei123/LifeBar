import Foundation

/// Native editable projection of the existing workspace; purchase history is not current stock.
struct ShoppingListProjection {
    struct Row: Identifiable {
        let id: String
        let product: [String: Any]
        let purchasedAt: String?
        var name: String { product["name"] as? String ?? "" }
        var details: String {
            var parts: [String] = []
            if let quantity = product["quantity"] as? NSNumber { parts.append(quantity.stringValue) }
            for key in ["unit", "brand", "size"] {
                if let value = product[key] as? String, !value.isEmpty { parts.append(value) }
            }
            return parts.joined(separator: " · ")
        }
    }
    let id: String
    let title: String
    let revision: Int
    let canEdit: Bool
    let rows: [Row]
    let purchases: [Row]
    static func read(_ data: Data?) -> ShoppingListProjection? {
        let object: [String: Any]
        if let data {
            do {
                guard let decoded = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
                object = decoded
            } catch { return nil }
        } else {
            object = ["revision": 0, "selectedListID": "groceries", "lists": [["id": "groceries", "name": "Shopping list", "permission": "edit", "items": []]]]
        }
        guard let id = object["selectedListID"] as? String, let lists = object["lists"] as? [[String: Any]],
              let list = lists.first(where: { $0["id"] as? String == id }), let name = list["name"] as? String,
              let items = list["items"] as? [[String: Any]], let revision = object["revision"] as? Int else { return nil }
        func row(_ value: [String: Any]) -> Row? {
            guard let id = value["id"] as? String, value["name"] is String else { return nil }
            var product: [String: Any] = [:]
            for key in ["name", "brand", "size", "quantity", "unit", "location"] { product[key] = value[key] ?? NSNull() }
            return Row(id: id, product: product, purchasedAt: value["purchasedAt"] as? String)
        }
        let rows = items.filter { $0["status"] as? String != "purchased" }.compactMap(row)
        let purchases = (object["purchases"] as? [[String: Any]] ?? []).filter { $0["listID"] as? String == id }.reversed().compactMap(row)
        guard Set(rows.map(\.id) + purchases.map(\.id)).count == rows.count + purchases.count else { return nil }
        return ShoppingListProjection(id: id, title: name, revision: revision,
            canEdit: list["permission"] as? String == "edit", rows: rows, purchases: purchases)
    }
}

struct HouseholdEntryDraft: Identifiable {
    let id = UUID()
    let targetID: String?
    let listID: String
    let revision: Int
    let isPurchase: Bool
    var name: String
    var quantity: String
    var unit: String
    var brand: String
    var size: String
    var location: String
    var hasPurchaseDate: Bool
    var purchaseDate: Date
    init(list: ShoppingListProjection, row: ShoppingListProjection.Row? = nil, isPurchase: Bool = false) {
        targetID = row?.id; listID = list.id; revision = list.revision; self.isPurchase = isPurchase
        name = row?.name ?? ""
        quantity = (row?.product["quantity"] as? NSNumber)?.stringValue ?? ""
        unit = row?.product["unit"] as? String ?? ""
        brand = row?.product["brand"] as? String ?? ""
        size = row?.product["size"] as? String ?? ""
        location = row?.product["location"] as? String ?? ""
        let date = row?.purchasedAt.flatMap { ISO8601DateFormatter().date(from: $0) }
        hasPurchaseDate = date != nil; purchaseDate = date ?? .now
    }
    func command() throws -> [String: Any] {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let amountText = quantity.trimmingCharacters(in: .whitespacesAndNewlines)
        let amount = Double(amountText)
        guard !trimmedName.isEmpty, trimmedName.count <= 200,
              amountText.isEmpty || amount.map({ $0.isFinite && $0 >= 0 }) == true else { throw ItemOperations.Failure.invalidInput }
        func optional(_ value: String) -> Any {
            let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? NSNull() : text as Any
        }
        var command: [String: Any] = ["kind": targetID == nil ? (isPurchase ? "PURCHASE" : "ADD") : "EDIT",
            "listID": listID, "targetID": targetID.map { $0 as Any } ?? NSNull(),
            "product": ["name": trimmedName, "quantity": amount.map { $0 as Any } ?? NSNull(), "unit": optional(unit),
                        "brand": optional(brand), "size": optional(size), "location": optional(location)]]
        if isPurchase { command["purchasedAt"] = hasPurchaseDate ? ISO8601DateFormatter().string(from: purchaseDate) as Any : NSNull() }
        return command
    }
}
