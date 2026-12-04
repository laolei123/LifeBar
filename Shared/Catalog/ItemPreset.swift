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
    /// Lifespan in days. For presets that start unopened this is the
    /// *unopened* shelf life; the countdown switches to `openedLifespanDays`
    /// when the user taps "Open".
    let cycleDays: Int
    let openedLifespanDays: Int?
    let estimatedPrice: Double

    var startsUnopened: Bool { openedLifespanDays != nil }

    /// Short label for the preset grid: "5d", "90d", "Sealed · 5d open".
    var lifespanLabel: String {
        if let opened = openedLifespanDays { return "\(opened)d once open" }
        return "\(cycleDays)d"
    }

    func makeItem(now: Date = .now) -> TrackedItem {
        TrackedItem(
            name: name,
            category: category,
            icon: icon,
            lifespanDays: cycleDays,
            estimatedPrice: estimatedPrice,
            isUnopened: startsUnopened,
            openedLifespanDays: openedLifespanDays,
            start: now
        )
    }
}
