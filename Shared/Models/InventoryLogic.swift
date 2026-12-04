import Foundation
import SwiftData

enum StorageLocation: String, Codable, CaseIterable, Identifiable, Sendable {
    case fridge = "Fridge", freezer = "Freezer", pantry = "Pantry"
    case cosmetics = "Cosmetics", household = "Household", other = "Other"
    var id: String { rawValue }
}

enum DateBasis: String, Codable, CaseIterable, Identifiable, Sendable {
    case actual = "Label expiry", estimated = "Estimated"
    var id: String { rawValue }
}

extension ItemSnapshot: Identifiable {
    var category: ItemCategory { ItemCategory(rawValue: categoryRaw) ?? .food }
    var lifeBarType: LifeBarType { LifeBarType(rawValue: lifeBarTypeRaw) ?? .expiry }
    var status: ItemStatus { statusRaw == "spoiled" ? .discarded : (ItemStatus(rawValue: statusRaw) ?? .active) }
    var location: StorageLocation { StorageLocation(rawValue: storageLocationRaw) ?? .other }
    var dateBadge: String {
        if isFrozen { return "Paused · thaw to recalculate" }
        if lifeBarType == .cycle { return "Cycle due · estimated" }
        return dateBasisRaw == DateBasis.actual.rawValue ? "Label expiry" : "Estimated expiry"
    }
    func progress(at now: Date) -> Double { makeItem().hpPercentage(at: now) }
    func remaining(at now: Date) -> String {
        if lifeBarType == .cycle, expiryDate <= now { return "Reset due" }
        return makeItem().remainingLabel(at: now)
    }
}

/// Theme-independent filtering, ordering and value accounting.
struct InventoryFilter {
    var search = ""
    var category: ItemCategory?
    var location: StorageLocation?

    func apply(to items: [ItemSnapshot], at now: Date, urgentOnly: Bool = false) -> [ItemSnapshot] {
        let text = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return items.filter { item in
            item.status == .active && (category == nil || item.category == category) &&
            (location == nil || item.location == location) &&
            (text.isEmpty || item.name.localizedCaseInsensitiveContains(text)) &&
            (!urgentOnly || (!item.isFrozen && (item.progress(at: now) < 0.2 ||
                item.expiryDate <= now.addingDays(Config.DailyDigest.urgentThresholdDays))))
        }.sorted { a, b in
            if a.isFrozen != b.isFrozen { return !a.isFrozen }
            let x = a.progress(at: now), y = b.progress(at: now)
            if x != y { return x < y }
            if a.expiryDate != b.expiryDate { return a.expiryDate < b.expiryDate }
            if a.name != b.name { return a.name.localizedStandardCompare(b.name) == .orderedAscending }
            return a.id.uuidString < b.id.uuidString
        }
    }
}

struct MonthlyValueSummary {
    let utilized: Double
    let waste: Double
    init(items: [ItemSnapshot], month: Date, calendar: Calendar = .current) {
        let interval = calendar.dateInterval(of: .month, for: month)
        let resolved = items.filter { item in
            guard !item.isSample, let date = item.resolvedAt, let interval else { return false }
            return date >= interval.start && date < interval.end && item.estimatedPrice.isFinite
        }
        utilized = resolved.filter { $0.status == .consumed }.reduce(0) { $0 + $1.estimatedPrice }
        waste = resolved.filter { $0.status == .discarded }.reduce(0) { $0 + $1.estimatedPrice }
    }
}

/// Resolution events survive a later cycle Reset. Undone events are excluded.
struct HistoryRecord: Identifiable {
    let id: UUID
    let item: ItemSnapshot
    var progressAtResolution: Double? = nil

    static func load(items: [ItemSnapshot], logs: [OperationLog]) throws -> [HistoryRecord] {
        var records: [HistoryRecord] = []
        let decoder = JSONDecoder()
        for log in logs where !log.undone && (log.kind == "Consume" || log.kind == "Discard") {
            if let after = log.resolution ?? log.after {
                let item = try decoder.decode(ItemSnapshot.self, from: after)
                let before = try log.before.map { try decoder.decode(ItemSnapshot.self, from: $0) }
                let progress = item.resolvedAt.map { before?.progress(at: $0) ?? item.progress(at: $0) }
                records.append(HistoryRecord(id: log.id, item: item, progressAtResolution: progress))
            }
        }
        // Keep resolved data imported before operation logging existed visible.
        for item in items where item.status != .active {
            if !records.contains(where: { $0.item.id == item.id && $0.item.resolvedAt == item.resolvedAt && $0.item.status == item.status }) {
                records.append(HistoryRecord(id: item.id, item: item))
            }
        }
        return records
    }
}
