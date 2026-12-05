//
//  ItemPreset.swift
//  LifeBar — Shared
//

import Foundation

/// A built-in one-tap template. Not persisted; turned into a `TrackedItem`.
struct ItemPreset: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let category: ItemCategory
    let icon: String
    /// Unverified historical catalog hints only. Never applied as purchased-product dates.
    let cycleDays: Int
    let openedLifespanDays: Int?
    let estimatedPrice: Double

    var startsUnopened: Bool { openedLifespanDays != nil }

    /// Reference labeling only; these hints have not been checked against an official storage dataset.
    var lifespanLabel: String {
        if ["contact_lenses", "contacts", "sunscreen", "smoke_battery"].contains(id) { return "Check product instructions" }
        if let opened = openedLifespanDays { return "Reference only: \(opened)d once open" }
        return "Reference only: \(cycleDays)d"
    }

    /// Catalog durations are unverified reference hints, never actual product dates.
    func makeItem(now: Date = .now) -> TrackedItem {
        let item = TrackedItem(name: name, category: category == .gear ? .household : category,
                               icon: icon, createdAt: now,
                               isUnopened: startsUnopened)
        if ["contact_lenses", "contacts", "sunscreen", "smoke_battery"].contains(id) {
            do {
                var record = try item.lifecycleRecord()
                record.product.safetySensitive = true
                try item.setLifecycleRecord(record)
            } catch { preconditionFailure("Empty preset lifecycle encoding failed: \(error)") }
        }
        return item
    }
}
