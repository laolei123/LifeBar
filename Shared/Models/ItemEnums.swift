//
//  ItemEnums.swift
//  LifeBar — Shared
//

import Foundation

/// Categories are suggestions independent of lifecycle type. `gear` is retained for old records.
enum ItemCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case uncategorized, food, pets, beauty, household, automotive, plants, fitness
    case documents, electronics, personalCare, office, custom, gear
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .uncategorized: "Uncategorized"
        case .food: "Food"
        case .pets: "Pets"
        case .beauty: "Beauty and Skincare"
        case .household, .gear: "Household"
        case .automotive: "Automotive"
        case .plants: "Plants and Gardening"
        case .fitness: "Fitness and Sports"
        case .documents: "Documents"
        case .electronics: "Electronics"
        case .personalCare: "Personal Care"
        case .office: "Office Supplies"
        case .custom: "Custom"
        }
    }
    var primaryActionTitle: String { "Completed" }
    var primaryActionSymbol: String { "checkmark.circle" }
    init(apiValue: String) {
        self = Self(rawValue: apiValue.trimmingCharacters(in: .whitespacesAndNewlines)) ?? .uncategorized
    }
}

/// Lifecycle state of a tracked item.
enum ItemStatus: String, Codable, CaseIterable, Sendable {
    case active
    case consumed
    case discarded
}

/// The two selectable MVP engines. Stored legacy raw values are deliberately separate.
enum PrimaryLifecycleType: String, Codable, CaseIterable, Identifiable, Sendable {
    case expiry, cycle
    var id: String { rawValue }
    var title: String { self == .expiry ? "Expiry" : "Cycle" }
}

/// Persisted compatibility vocabulary. Consumption/usage cannot be selected for a new MVP item.
enum LifeBarType: String, Codable, Sendable {
    case expiry, consumption, usage, cycle
}

enum LifeBarStatus: String, Sendable {
    case healthy, attention, expiringSoon, expired, unknown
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
