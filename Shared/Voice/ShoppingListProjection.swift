import Foundation

/// Native editable projection of the existing workspace; purchase history is not current stock.
struct ShoppingListProjection {
    struct Row: Identifiable {
        let id: String
        let product: [String: Any]
        let purchasedAt: String?
        let metadata: [String: Any]
        var name: String { product["name"] as? String ?? "" }
        var details: String {
            var parts: [String] = []
            if let quantity = product["quantity"] as? NSNumber { parts.append(quantity.stringValue) }
            for key in ["unit", "brand", "size"] {
                if let value = product[key] as? String, !value.isEmpty { parts.append(value) }
            }
            if let merchant = metadata["merchant"] as? String { parts.append(merchant) }
            if let total = metadata["totalMinor"] as? NSNumber, let currency = metadata["currency"] as? String { parts.append(RecordedMoney.display(total.int64Value, currency: currency)) }
            return parts.joined(separator: " · ")
        }
    }
    let id: String
    let title: String
    let revision: Int
    let canEdit: Bool
    let rows: [Row]
    let purchases: [Row]
    var completed: [Row] = []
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
            return Row(id: id, product: product, purchasedAt: value["purchasedAt"] as? String, metadata: value)
        }
        let rows = items.filter { !["purchased", "checked"].contains($0["status"] as? String ?? "") }.compactMap(row)
        let purchases = (object["purchases"] as? [[String: Any]] ?? []).filter { $0["listID"] as? String == id }.reversed().compactMap(row)
        guard Set(rows.map(\.id) + purchases.map(\.id)).count == rows.count + purchases.count else { return nil }
        return ShoppingListProjection(id: id, title: name, revision: revision,
            canEdit: list["permission"] as? String == "edit", rows: rows, purchases: purchases, completed: items.filter { $0["status"] as? String == "checked" }.compactMap(row))
    }
}

struct HouseholdEntryDraft: Identifiable, Codable {
    var id = UUID()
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
    var merchant: String
    var currency: String
    var unitPrice: String
    var total: String
    var isInventory = false
    var stock = "unknown"
    var confirmStock = false
    var sourceEvidence: String? = nil
    var originalPurchaseDate: String? = nil
    var hasPurchaseDate: Bool
    var purchaseDate: Date
    init(list: ShoppingListProjection, row: ShoppingListProjection.Row? = nil, isPurchase: Bool = false, newRecord: Bool = false) {
        targetID = newRecord ? nil : row?.id; listID = list.id; revision = list.revision; self.isPurchase = isPurchase
        name = row?.name ?? ""
        quantity = (row?.product["quantity"] as? NSNumber)?.stringValue ?? ""
        unit = row?.product["unit"] as? String ?? ""
        brand = row?.product["brand"] as? String ?? ""
        size = row?.product["size"] as? String ?? ""
        location = row?.product["location"] as? String ?? ""
        sourceEvidence = row?.metadata["sourceText"] as? String
        merchant = row?.metadata["merchant"] as? String ?? ""
        currency = row?.metadata["currency"] as? String ?? "USD"
        unitPrice = RecordedMoney.editable((row?.metadata["unitPriceMinor"] as? NSNumber)?.int64Value, currency: currency)
        total = RecordedMoney.editable((row?.metadata["totalMinor"] as? NSNumber)?.int64Value, currency: currency)
        originalPurchaseDate = row?.purchasedAt
        let date = row?.purchasedAt.flatMap(RecordedPurchaseDate.parse)
        hasPurchaseDate = date != nil; purchaseDate = date ?? .now
    }
    @MainActor
    init(inventory: ItemSnapshot, list: ShoppingListProjection) throws {
        var data = try inventory.householdData.map(HouseholdVoiceRuntime.object) ?? [:]
        let record = try inventory.makeItem().lifecycleRecord()
        data["name"] = inventory.name
        if data["brand"] == nil { data["brand"] = record.product.brand.map { $0 as Any } ?? NSNull() }
        if data["size"] == nil { data["size"] = record.product.size.map { $0 as Any } ?? NSNull() }
        if data["location"] == nil { data["location"] = record.storage.location.map { $0 as Any } ?? NSNull() }
        self.init(list: list, row: ShoppingListProjection.Row(id: inventory.id.uuidString.lowercased(), product: data, purchasedAt: nil, metadata: data))
        isInventory = true; stock = data["stock"] as? String ?? "unknown"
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
        var command: [String: Any] = ["kind": isInventory ? "EDIT_STOCK" : targetID == nil ? (isPurchase ? "PURCHASE" : "ADD") : "EDIT",
            "listID": listID, "targetID": targetID.map { $0 as Any } ?? NSNull(),
            "product": ["name": trimmedName, "quantity": amount.map { $0 as Any } ?? NSNull(), "unit": optional(unit),
                        "brand": optional(brand), "size": optional(size), "location": optional(location)]]
        if isInventory { command["stock"] = stock; command["confirmed"] = confirmStock }
        if isPurchase {
            if hasPurchaseDate {
                if let originalPurchaseDate, RecordedPurchaseDate.parse(originalPurchaseDate) == purchaseDate { command["purchasedAt"] = originalPurchaseDate }
                else { command["purchasedAt"] = RecordedPurchaseDate.civil(purchaseDate) }
            } else { command["purchasedAt"] = NSNull() }
            command["timeZone"] = TimeZone.current.identifier
            command["merchant"] = optional(merchant)
            let price = try RecordedMoney.parse(unitPrice, currency: currency), amount = try RecordedMoney.parse(total, currency: currency)
            command["currency"] = price == nil && amount == nil ? NSNull() : currency as Any
            command["unitPriceMinor"] = price.map { $0 as Any } ?? NSNull()
            command["totalMinor"] = amount.map { $0 as Any } ?? NSNull()
            if targetID == nil { command["sourceKind"] = "manual" }
        }
        return command
    }
}

/// Decimal input becomes integer minor units; no floating-point purchase totals.
enum RecordedMoney {
    static let currencies = ["USD", "EUR", "GBP", "CAD", "AUD", "CNY", "JPY"]
    static func scale(_ currency: String) -> Int { currency == "JPY" ? 0 : 2 }
    static func parse(_ text: String, currency: String) throws -> Int64? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return nil }
        guard currencies.contains(currency), value.range(of: "^[0-9]+(?:\\.[0-9]+)?$", options: .regularExpression) != nil,
              let amount = Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")) else { throw ItemOperations.Failure.invalidInput }
        let factor = Decimal(currency == "JPY" ? 1 : 100)
        var minor = amount * factor, rounded = Decimal()
        NSDecimalRound(&rounded, &minor, 0, .plain)
        guard minor == rounded, rounded >= 0, rounded <= Decimal(1_000_000_000_000 as Int64) else { throw ItemOperations.Failure.invalidInput }
        return NSDecimalNumber(decimal: rounded).int64Value
    }
    static func editable(_ minor: Int64?, currency: String) -> String {
        guard let minor else { return "" }
        return NSDecimalNumber(decimal: Decimal(minor) / Decimal(currency == "JPY" ? 1 : 100)).stringValue
    }
    static func display(_ minor: Int64, currency: String) -> String {
        let formatter = NumberFormatter(); formatter.numberStyle = .currency; formatter.currencyCode = currency
        return formatter.string(from: NSDecimalNumber(decimal: Decimal(minor) / Decimal(currency == "JPY" ? 1 : 100))) ?? "\(currency) \(editable(minor, currency: currency))"
    }
}

enum RecordedPurchaseDate {
    static func parse(_ raw: String) -> Date? {
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: raw) { return date }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: raw) { return date }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"; formatter.isLenient = false
        guard let date = formatter.date(from: raw), formatter.string(from: date) == raw else { return nil }; return date
    }
    static func civil(_ date: Date) -> String {
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"; return formatter.string(from: date)
    }
}

/// Additive workspace purchase header, independent of item prices, inventory and tracking.
struct RecordedTransactionDraft: Identifiable {
    let id = UUID()
    let targetID: String?
    let listID: String
    let revision: Int
    var merchant: String
    var currency: String
    var total: String
    var hasDate: Bool
    var date: Date
    var originalDate: String?
    var subtotal: String
    var discount: String
    var tax: String
    init(listID: String, revision: Int, record: [String: Any]? = nil) {
        targetID = record?["id"] as? String; self.listID = listID; self.revision = revision
        merchant = record?["merchant"] as? String ?? ""; currency = record?["currency"] as? String ?? "USD"
        total = RecordedMoney.editable((record?["totalMinor"] as? NSNumber)?.int64Value, currency: currency)
        subtotal = RecordedMoney.editable((record?["subtotalMinor"] as? NSNumber)?.int64Value, currency: currency)
        discount = RecordedMoney.editable((record?["discountMinor"] as? NSNumber)?.int64Value, currency: currency)
        tax = RecordedMoney.editable((record?["taxMinor"] as? NSNumber)?.int64Value, currency: currency)
        originalDate = record?["purchasedAt"] as? String
        let parsed = originalDate.flatMap(RecordedPurchaseDate.parse); hasDate = parsed != nil; date = parsed ?? .now
    }
    func command() throws -> [String: Any] {
        let amount = try RecordedMoney.parse(total, currency: currency)
        let store = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        var command: [String: Any] = ["kind": targetID == nil ? "RECORD_TRANSACTION" : "EDIT_TRANSACTION", "listID": listID,
            "targetID": targetID.map { $0 as Any } ?? NSNull(), "merchant": store.isEmpty ? NSNull() : store as Any,
            "currency": currency.isEmpty ? NSNull() : currency as Any, "totalMinor": amount.map { $0 as Any } ?? NSNull(),
            "purchasedAt": hasDate ? (originalDate.flatMap(RecordedPurchaseDate.parse) == date ? (originalDate ?? RecordedPurchaseDate.civil(date)) : RecordedPurchaseDate.civil(date)) as Any : NSNull(),
            "subtotalMinor": try RecordedMoney.parse(subtotal, currency: currency).map { $0 as Any } ?? NSNull(),
            "discountMinor": try RecordedMoney.parse(discount, currency: currency).map { $0 as Any } ?? NSNull(),
            "taxMinor": try RecordedMoney.parse(tax, currency: currency).map { $0 as Any } ?? NSNull(),
            "timeZone": TimeZone.current.identifier]
        if targetID == nil { command["sourceKind"] = "manual" }; return command
    }
}
