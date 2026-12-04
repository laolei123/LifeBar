//
//  ItemEnums.swift
//  LifeBar — Shared
//

import Foundation

/// What kind of thing is being tracked. Drives which swipe actions are offered
/// (`.food` → Consumed / Freeze, `.gear` → Replaced).
enum ItemCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case food
    case gear

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .food: "Food"
        case .gear: "Gear"
        }
    }

    /// Title for the primary "done" action (swipe right / widget ✓).
    var primaryActionTitle: String {
        switch self {
        case .food: "Consumed"
        case .gear: "Replaced"
        }
    }

    var primaryActionSymbol: String {
        switch self {
        case .food: "checkmark.circle.fill"
        case .gear: "arrow.triangle.2.circlepath"
        }
    }

    /// Lenient parser for the AI backend ("food", "Food", "household", …).
    init(apiValue: String) {
        switch apiValue.lowercased().trimmingCharacters(in: .whitespaces) {
        case "gear", "household", "consumable", "non-food", "nonfood", "personal_care":
            self = .gear
        default:
            self = .food
        }
    }
}

/// Lifecycle state of a tracked item.
enum ItemStatus: String, Codable, CaseIterable, Sendable {
    case active
    case consumed
    case discarded
}

/// Bucketed HP state — the theme layer (Phase 2) maps these to colors.
///  - healthy  > 50%      → #25C7A6
///  - warning  20%–50%    → #F59E0B
///  - critical < 20%      → #EF4444 + breathing pulse
///  - frozen   (any HP)   → #38BDF8
enum LifeBarType: String, Codable, Sendable {
    case expiry
    case cycle
}

enum LifeBarStatus: String, Sendable {
    case healthy, attention, expiringSoon, expired
}

enum HPLevel: String, Sendable {
    case healthy
    case warning
    case critical
    case frozen

    static let healthyThreshold = 0.5
    static let criticalThreshold = 0.2

    init(percentage: Double, isFrozen: Bool) {
        if isFrozen {
            self = .frozen
        } else if percentage > Self.healthyThreshold {
            self = .healthy
        } else if percentage >= Self.criticalThreshold {
            self = .warning
        } else {
            self = .critical
        }
    }
}
