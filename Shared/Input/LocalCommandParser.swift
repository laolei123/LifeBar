import Foundation

/// Deliberately bounded offline English fallback. Unknown clauses fail as a whole; no partial execution.
/// Richer provider adapters can produce the same validated InputProposal.
enum LocalCommandParser {
    enum Failure: LocalizedError {
        case unsupported, noMatch(String)
        var errorDescription: String? {
            switch self {
            case .unsupported: "I couldn't resolve that change. Edit the text, or use manual entry."
            case .noMatch(let name): "Which item do you mean by \(name)? Edit the name or add it manually."
            }
        }
    }
    static func proposal(text: String, inventory: [ItemSnapshot], requestID: UUID, at now: Date = .now,
                         calendar: Calendar = .current) throws -> InputProposal {
        guard text.utf8.count <= 16_000 else { throw Failure.unsupported }
        let separated = text.replacingOccurrences(of: "\\b(and|but)\\b", with: ",", options: [.regularExpression, .caseInsensitive])
        let clauses = separated.components(separatedBy: CharacterSet(charactersIn: ",.;\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var intents: [StructuredIntent] = []
        var adding = false
        func matching(_ name: String, broad: Bool = false) throws -> [UUID] {
            let key = normalized(name)
            let matches = inventory.filter { item in
                guard item.statusRaw == "active" else { return false }
                if broad && key == "old groceries" { return item.categoryRaw == ItemCategory.food.rawValue }
                if broad && ["skincare", "skincare products"].contains(key) { return [ItemCategory.beauty.rawValue, ItemCategory.personalCare.rawValue].contains(item.categoryRaw) }
                return normalized(item.name) == key
            }.map(\.id)
            guard !matches.isEmpty else { throw Failure.noMatch(name) }
            return matches
        }
        for original in clauses {
            let clause = original.replacingOccurrences(of: "^I\\s+", with: "", options: [.regularExpression, .caseInsensitive])
            let lower = clause.lowercased()
            if lower.hasPrefix("haven't updated") || lower.hasPrefix("have not updated") { adding = false; continue }
            if lower.hasPrefix("bought ") {
                let name = String(clause.dropFirst(7)).trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { throw Failure.unsupported }
                intents.append(StructuredIntent(action: .purchase, item: try addition(name, at: now)))
                adding = true; continue
            }
            if lower.hasSuffix(" is finished") || lower.hasPrefix("finished ") {
                let name = lower.hasPrefix("finished ") ? String(clause.dropFirst(9)) : String(clause.dropLast(12))
                let ids = try matching(name)
                intents.append(StructuredIntent(action: .consume, targetIDs: ids, requiresConfirmation: ids.count > 1))
            } else if lower.hasPrefix("opened ") {
                var name = String(clause.dropFirst(7)), opened = now
                if name.lowercased().hasSuffix(" yesterday") {
                    name = String(name.dropLast(10))
                    guard let date = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)) else { throw Failure.unsupported }
                    opened = date
                } else if name.lowercased().hasSuffix(" today") { name = String(name.dropLast(6)) }
                let ids = try matching(name)
                intents.append(StructuredIntent(action: .open, targetIDs: ids, occurredAt: opened, requiresConfirmation: ids.count > 1))
            } else if lower.hasPrefix("replaced ") || lower.hasPrefix("completed ") {
                let name = String(clause.dropFirst(lower.hasPrefix("replaced ") ? 9 : 10))
                let ids = try matching(name)
                intents.append(StructuredIntent(action: .completeCycle, targetIDs: ids, requiresConfirmation: ids.count > 1))
            } else if lower.hasSuffix(" are gone") || lower.hasSuffix(" is gone") {
                let name = String(clause.dropLast(lower.hasSuffix(" are gone") ? 9 : 8))
                let ids = try matching(name, broad: true)
                intents.append(StructuredIntent(action: .consume, targetIDs: ids, completionOutcome: .noLongerPresent, requiresConfirmation: true,
                    clarification: "Choose the items that are gone. Their completion dates will remain unknown."))
            } else if lower.hasSuffix(" are still there") || lower.hasSuffix(" is still here") {
                let name = String(clause.dropLast(lower.hasSuffix(" are still there") ? 16 : 14))
                let ids = try matching(name, broad: true)
                intents.append(StructuredIntent(action: .stillHere, targetIDs: ids))
            } else if lower.hasPrefix("rename "), let range = clause.range(of: " to ", options: .caseInsensitive) {
                let old = String(clause[clause.index(clause.startIndex, offsetBy: 7)..<range.lowerBound])
                let name = String(clause[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { throw Failure.unsupported }
                let ids = try matching(old)
                intents.append(StructuredIntent(action: .update, targetIDs: ids, patch: ItemMetadataPatch(name: name), requiresConfirmation: ids.count > 1))
            } else if adding {
                intents.append(StructuredIntent(action: .purchase, item: try addition(clause, at: now)))
                continue
            } else { throw Failure.unsupported }
            adding = false
        }
        guard !intents.isEmpty, intents.count <= 200 else { throw Failure.unsupported }
        return InputProposal(requestID: requestID, method: .voice, intents: intents)
    }
    private static func addition(_ name: String, at now: Date) throws -> ItemSnapshot {
        let key = normalized(name)
        let category: ItemCategory
        switch key {
        case "milk", "tomatoes", "tomato", "blueberries", "apples", "apple": category = .food
        case "face cream", "skincare": category = .beauty
        case "water filter", "air filter": category = .household
        default: category = .uncategorized
        }
        let item = TrackedItem(name: name, category: category, createdAt: now)
        if category != .uncategorized {
            var record = try item.lifecycleRecord()
            record.product.categoryEvidence = Evidence(source: .localRule, verification: .estimated, reference: "Small offline name dictionary; correctable suggestion")
            try item.setLifecycleRecord(record)
        }
        return ItemSnapshot(item)
    }
    private static func normalized(_ text: String) -> String {
        text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "^(the |a |an |new |two |one |[0-9]+ )+", with: "", options: .regularExpression)
    }
}
