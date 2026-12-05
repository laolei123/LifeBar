//
//  AppGroupDefaults.swift
//  LifeBar — Shared
//
//  UserDefaults shared between App and Widget via the App Group.
//  Use with SwiftUI: @AppStorage(DefaultsKey.isExploringSampleFridge, store: .appGroup)
//

import Foundation

extension UserDefaults {
    /// Shared suite. Falls back to `.standard` if the App Group isn't configured.
    static var appGroup: UserDefaults { UserDefaults(suiteName: Config.appGroupID) ?? .standard }
}

enum DefaultsKey {
    // Sample Fridge
    static let didSeedSampleFridge = "didSeedSampleFridge"
    static let isExploringSampleFridge = "isExploringSampleFridge"

    // Theme ("minimalist" | "pixel")
    static let selectedTheme = "selectedTheme"

    // Monetization (V1.0 local tracking)
    static let isProCached = "isProCached"
    static let aiScanCount = "aiScanCount"
    static let aiScanMonthKey = "aiScanMonthKey"

    // Daily Digest
    static let digestEnabled = "digestEnabled"
    static let digestHour = "digestHour"
    static let digestMinute = "digestMinute"
}

/// Usage observation only; independent of entitlement/purchase policy.
enum AIScanQuota {

    private static var defaults: UserDefaults { .appGroup }

    private static func monthKey(for date: Date = .now) -> String {
        let c = Calendar.current.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }

    private static func rollOverIfNeeded(now: Date = .now) {
        let current = monthKey(for: now)
        if defaults.string(forKey: DefaultsKey.aiScanMonthKey) != current {
            defaults.set(current, forKey: DefaultsKey.aiScanMonthKey)
            defaults.set(0, forKey: DefaultsKey.aiScanCount)
        }
    }

    static func usedThisMonth(now: Date = .now) -> Int {
        rollOverIfNeeded(now: now)
        return defaults.integer(forKey: DefaultsKey.aiScanCount)
    }

    /// No product limits are enforced during Phase 1.5. Server-backed policy can supply a limit later.
    static func remaining(limit: Int? = nil, now: Date = .now) -> Int? {
        limit.map { max(0, $0 - usedThisMonth(now: now)) }
    }

    static func recordScan(now: Date = .now) {
        rollOverIfNeeded(now: now)
        defaults.set(defaults.integer(forKey: DefaultsKey.aiScanCount) + 1, forKey: DefaultsKey.aiScanCount)
    }
}
