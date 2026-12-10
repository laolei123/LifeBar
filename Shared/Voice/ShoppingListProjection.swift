import Foundation

/// Read-only native presentation of the existing workspace. No model-generated chat history.
struct ShoppingListProjection {
    struct Row: Identifiable {
        let id: String
        let name: String
        let details: String
    }
    let title: String
    let rows: [Row]
    private static func decode(_ data: Data) -> Any? {
        do { return try JSONSerialization.jsonObject(with: data) } catch { return nil }
    }
    static func read(_ data: Data?) -> ShoppingListProjection? {
        guard let data, let decoded = decode(data), let object = decoded as? [String: Any],
              let id = object["selectedListID"] as? String,
              let lists = object["lists"] as? [[String: Any]], let list = lists.first(where: { $0["id"] as? String == id }),
              let name = list["name"] as? String, let items = list["items"] as? [[String: Any]] else { return nil }
        let rows = items.filter { $0["status"] as? String != "purchased" }.compactMap { value -> Row? in
            guard let id = value["id"] as? String, let name = value["name"] as? String else { return nil }
            var details: [String] = []
            if let quantity = value["quantity"] as? NSNumber { details.append(quantity.stringValue) }
            for key in ["unit", "brand", "size"] { if let text = value[key] as? String { details.append(text) } }
            return Row(id: id, name: name, details: details.joined(separator: " · "))
        }
        guard Set(rows.map(\.id)).count == rows.count else { return nil }
        return ShoppingListProjection(title: name, rows: rows)
    }
}
