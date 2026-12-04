//
//  TrackedItem+HP.swift
//  LifeBar — Shared
//
//  HP math. Kept free of UI so the app, widget and notifications agree.
//
//  HP uses elapsed seconds; day labels use the injected calendar.
//  No daily database updates, resolution, or automatic deletion.
//

import Foundation

extension TrackedItem {

    static let secondsPerDay: TimeInterval = 86_400
    /// Durations use absolute elapsed time: one day is 24 hours, including DST.
    var totalLifespan: TimeInterval {
        max(expiryDate.timeIntervalSince(createdAt), 1)
    }

    /// 0.0 … 1.0
    func hpPercentage(at now: Date = .now) -> Double {
        let reference = isFrozen ? (frozenAt ?? now) : now
        let remainingTime = expiryDate.timeIntervalSince(reference)
        return max(0.0, min(1.0, remainingTime / totalLifespan))
    }

    var hpPercentage: Double { hpPercentage() }

    func hpLevel(at now: Date = .now) -> HPLevel {
        HPLevel(percentage: hpPercentage(at: now), isFrozen: isFrozen)
    }

    /// Calendar-day difference for labels; expiry itself is an exact instant.
    func remainingDays(at now: Date = .now, calendar: Calendar = .current) -> Int {
        let reference = isFrozen ? (frozenAt ?? now) : now
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: reference),
                                       to: calendar.startOfDay(for: expiryDate)).day ?? 0
    }

    func isExpired(at now: Date = .now) -> Bool {
        !isFrozen && expiryDate <= now
    }

    func lifeBarStatus(at now: Date = .now) -> LifeBarStatus {
        let percentage = hpPercentage(at: now)
        if percentage <= 0 { return .expired }
        if percentage < HPLevel.criticalThreshold { return .expiringSoon }
        if percentage <= HPLevel.healthyThreshold { return .attention }
        return .healthy
    }

    /// Card label: "5d left", "Today", "Expired", "Frozen".
    func remainingLabel(at now: Date = .now) -> String {
        if isFrozen { return "Frozen" }
        if isExpired(at: now) { return "Expired" }
        let days = remainingDays(at: now)
        return days <= 0 ? "Today" : "\(days)d left"
    }

    /// Whole days the item has been alive (for the RIP card: "Lived 5 days").
    func daysLived(until end: Date? = nil) -> Int {
        let endDate = end ?? resolvedAt ?? .now
        return max(1, Calendar.current.dateComponents([.day], from: createdAt, to: endDate).day ?? 1)
    }
}

// MARK: - Sorting

extension Array where Element == TrackedItem {
    /// Most urgent first: lowest HP, then soonest expiry, then name.
    func sortedByUrgency(at now: Date = .now) -> [TrackedItem] {
        sorted { a, b in
            let hpA = a.hpPercentage(at: now), hpB = b.hpPercentage(at: now)
            if hpA != hpB { return hpA < hpB }
            if a.expiryDate != b.expiryDate { return a.expiryDate < b.expiryDate }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }
}
