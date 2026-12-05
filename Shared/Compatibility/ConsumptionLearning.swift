import Foundation

/// Explainable, local estimate: recent observations weighted more; wide ranges, never exact remaining stock.
enum ConsumptionLearning {
    static func durationRange(periods: [Double]) -> ValueRange? {
        let valid = Array(periods.filter { $0.isFinite && $0 > 0 && $0 <= 36_500 }.suffix(30))
        guard valid.count >= 3 else { return nil }
        let sorted = valid.sorted()
        let median = sorted[sorted.count / 2]
        // Extreme interruptions/purchase gaps do not define normal consumption.
        let ordinary = valid.filter { $0 >= median * 0.4 && $0 <= median * 2.5 }
        guard ordinary.count >= 3 else { return nil }
        var total = 0.0, weights = 0.0
        for (index, days) in ordinary.enumerated() {
            let weight = Double(index + 1)
            total += days * weight; weights += weight
        }
        let mean = total / weights
        let deviation = sqrt(ordinary.reduce(0) { $0 + pow($1 - mean, 2) } / Double(ordinary.count))
        let margin = max(max(mean * 0.15, deviation * 2), 1)
        return ValueRange(lower: max(1, mean - margin), upper: mean + margin)
    }
    /// Normalize known package sizes in the same unit. Never mix known and unknown capacities or convert units implicitly.
    static func comparableDurations(data: ConsumptionData) -> [Double] {
        data.completedPeriods.compactMap { period in
            guard period.unit == data.unit else { return nil }
            if let current = data.initial?.value, let previous = period.initialQuantity, previous > 0 {
                let normalized = period.durationDays * current / previous
                return normalized.isFinite && normalized > 0 ? normalized : nil
            }
            return data.initial == nil && period.initialQuantity == nil ? period.durationDays : nil
        }
    }
    static func calibratedRate(previous: Sourced<ValueRange>?, previousDate: Date?, current: Sourced<ValueRange>, now: Date) -> Sourced<ValueRange>? {
        guard let previous, let previousDate else { return nil }
        let days = now.timeIntervalSince(previousDate) / 86_400
        guard days >= 1 else { return nil }
        let low = previous.value.lower - current.value.upper
        let high = previous.value.upper - current.value.lower
        guard low > 0, high >= low else { return nil }
        let range = ValueRange(lower: low / days * 0.85, upper: high / days * 1.15)
        guard range.isValid else { return nil }
        return Sourced(value: range,
            evidence: Evidence(source: .historical, verification: .estimated, reference: "Change between two local calibrations, with uncertainty margin"))
    }
    static func rate(initial: Double?, periods: [Double]) -> Sourced<ValueRange>? {
        guard let initial, initial.isFinite, initial > 0, let duration = durationRange(periods: periods) else { return nil }
        return Sourced(value: ValueRange(lower: initial / duration.upper, upper: initial / duration.lower),
            evidence: Evidence(source: .historical, verification: .estimated, reference: "Recent completed periods; weighted mean with variation"))
    }
}

struct DuplicateCandidate: Equatable, Sendable {
    var itemID: UUID
    var sameProduct: Bool
    /// Similar products can be separate batches; this never authorizes merging.
    var requiresMergeConfirmation: Bool = true
}
enum DuplicateDetection {
    static func candidates(for proposed: ItemSnapshot, inventory: [ItemSnapshot]) throws -> [DuplicateCandidate] {
        let details = try proposed.makeItem().lifecycleRecord()
        return try inventory.filter { $0.id != proposed.id && $0.statusRaw == "active" }.compactMap { item in
            let other = try item.makeItem().lifecycleRecord()
            let sameBarcode = details.product.barcode != nil && details.product.barcode == other.product.barcode
            let sameName = proposed.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX")) ==
                item.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            return sameBarcode || sameName ? DuplicateCandidate(itemID: item.id, sameProduct: sameBarcode || sameName) : nil
        }
    }
}
