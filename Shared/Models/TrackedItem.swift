//
//  TrackedItem.swift
//  LifeBar — Shared (App + Widget targets)
//
//  Tracked item model; durable history is stored separately in OperationLog.
//
//  Implementation note on enums: SwiftData on iOS 17 cannot reliably use enum
//  properties inside `#Predicate` (and @Query filters). So `category` / `status`
//  are persisted as raw Strings (`categoryRaw`, `statusRaw`) and exposed through
//  typed computed properties with the names from the spec. Always filter with
//  the static predicates at the bottom of this file.
//

import Foundation
import SwiftData

@Model
final class TrackedItem {

    // MARK: Persisted properties

    @Attribute(.unique) var id: UUID = UUID()
    var lifeBarTypeRaw: String = LifeBarType.expiry.rawValue
    var name: String = ""
    var sourceMetadata: Data?
    var quantity: Double = 1
    var storageLocationRaw: String = StorageLocation.fridge.rawValue
    var dateBasisRaw: String = DateBasis.estimated.rawValue
    var categoryRaw: String = ItemCategory.food.rawValue
    /// Icon key ("vegetable", "air_filter", …) or a raw SF Symbol name.
    /// Resolve with `IconCatalog.symbolName(for:category:)`.
    var icon: String = "food"
    /// Start of the *current* lifespan (reset on Replace / Open).
    var createdAt: Date = Date.now
    var expiryDate: Date = Date.now
    /// Duration used when Reset starts a new cycle.
    var cycleDays: Int = 1
    var estimatedPrice: Double = 0.0
    var statusRaw: String = ItemStatus.active.rawValue

    /// HP pauses at frozenAt. Thaw shifts both dates by the frozen duration.
    var isFrozen: Bool = false
    var frozenAt: Date?

    /// Shows the "Unopened" badge + "Open" pill. Opening restarts the countdown
    /// with `openedLifespanDays`.
    var isUnopened: Bool = false
    var openedLifespanDays: Int?

    /// Compressed JPEG thumbnail (1-tap Leftovers). Stored outside the SQLite row.
    @Attribute(.externalStorage) var photoData: Data?

    /// When the item was marked consumed or explicitly discarded.
    var resolvedAt: Date?

    /// True for the first-launch "Sample Fridge" items. Excluded from stats and
    /// removed by "Clear & Start".
    var isSample: Bool = false

    // MARK: Typed accessors (spec names)

    var category: ItemCategory {
        get { ItemCategory(rawValue: categoryRaw) ?? .food }
        set { categoryRaw = newValue.rawValue }
    }

    var lifeBarType: LifeBarType {
        get { LifeBarType(rawValue: lifeBarTypeRaw) ?? .expiry }
        set { lifeBarTypeRaw = newValue.rawValue }
    }

    var status: ItemStatus {
        get { statusRaw == "spoiled" ? .discarded : (ItemStatus(rawValue: statusRaw) ?? .active) }
        set { statusRaw = newValue.rawValue }
    }

    // MARK: Init

    init(
        id: UUID = UUID(),
        name: String,
        category: ItemCategory,
        icon: String,
        lifeBarType: LifeBarType? = nil,
        createdAt: Date = .now,
        expiryDate: Date,
        cycleDays: Int,
        estimatedPrice: Double = 0.0,
        status: ItemStatus = .active,
        isFrozen: Bool = false,
        frozenAt: Date? = nil,
        isUnopened: Bool = false,
        openedLifespanDays: Int? = nil,
        photoData: Data? = nil,
        resolvedAt: Date? = nil,
        isSample: Bool = false
    ) {
        self.id = id
        self.name = name
        self.categoryRaw = category.rawValue
        self.lifeBarTypeRaw = (lifeBarType ?? (category == .gear ? .cycle : .expiry)).rawValue
        self.icon = icon
        self.createdAt = createdAt
        self.expiryDate = expiryDate
        self.cycleDays = max(1, cycleDays)
        self.estimatedPrice = estimatedPrice
        self.statusRaw = status.rawValue
        self.isFrozen = isFrozen
        self.frozenAt = frozenAt
        self.isUnopened = isUnopened
        self.openedLifespanDays = openedLifespanDays
        self.photoData = photoData
        self.resolvedAt = resolvedAt
        self.isSample = isSample
    }

    /// Convenience: start a fresh lifespan of `days` from `start`.
    convenience init(
        name: String,
        category: ItemCategory,
        icon: String,
        lifeBarType: LifeBarType? = nil,
        lifespanDays days: Int,
        estimatedPrice: Double = 0.0,
        isUnopened: Bool = false,
        openedLifespanDays: Int? = nil,
        photoData: Data? = nil,
        isSample: Bool = false,
        start: Date = .now
    ) {
        let days = max(1, days)
        self.init(
            name: name,
            category: category,
            icon: icon,
            lifeBarType: lifeBarType,
            createdAt: start,
            expiryDate: start.addingDays(days),
            cycleDays: days,
            estimatedPrice: estimatedPrice,
            isUnopened: isUnopened,
            openedLifespanDays: openedLifespanDays,
            photoData: photoData,
            isSample: isSample
        )
    }
}

// MARK: - Query predicates

extension TrackedItem {

    static var activePredicate: Predicate<TrackedItem> {
        let raw = ItemStatus.active.rawValue
        return #Predicate<TrackedItem> { $0.statusRaw == raw }
    }

    static var consumedPredicate: Predicate<TrackedItem> {
        let raw = ItemStatus.consumed.rawValue
        return #Predicate<TrackedItem> { $0.statusRaw == raw && $0.isSample == false }
    }

    static var discardedPredicate: Predicate<TrackedItem> {
        let raw = ItemStatus.discarded.rawValue
        return #Predicate<TrackedItem> { ($0.statusRaw == raw || $0.statusRaw == "spoiled") && $0.isSample == false }
    }

    static var samplePredicate: Predicate<TrackedItem> {
        #Predicate<TrackedItem> { $0.isSample == true }
    }

    static func predicate(id: UUID) -> Predicate<TrackedItem> {
        #Predicate<TrackedItem> { $0.id == id }
    }
}

// MARK: - Date helper

extension Date {
    func addingDays(_ days: Int) -> Date {
        addingTimeInterval(Double(days) * TrackedItem.secondsPerDay)
    }
}
