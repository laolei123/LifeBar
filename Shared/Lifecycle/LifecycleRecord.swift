import Foundation

enum DataSource: String, Codable, Sendable {
    case localRule, printedProduct, user, manufacturer, officialGuidance, barcode, historical, aiEstimate, legacy, unknown
}
enum Verification: String, Codable, Sendable { case verified, estimated, needsConfirmation, unknown }

/// Confidence comes from evidence, not a model's self-reported score.
struct Evidence: Codable, Equatable, Sendable {
    var source: DataSource = .unknown
    var verification: Verification = .unknown
    var reference: String? = nil
    var observedText: String? = nil
    var ocrQuality: Double? = nil
    var userConfirmed: Bool = false

    var permitsVerified: Bool {
        verification == .verified && [.printedProduct, .user, .manufacturer, .officialGuidance, .barcode].contains(source) && (userConfirmed ||
            ((source == .manufacturer || source == .officialGuidance) && reference.map({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) == true))
    }
}
struct Sourced<Value: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    var value: Value
    var evidence: Evidence
}
struct ValueRange: Codable, Equatable, Sendable {
    var lower: Double
    var upper: Double
    var isValid: Bool { lower.isFinite && upper.isFinite && lower >= 0 && upper >= lower }
}
struct DateRange: Codable, Equatable, Sendable {
    var earliest: Date
    var latest: Date
    var isValid: Bool { earliest.timeIntervalSinceReferenceDate.isFinite && latest >= earliest && latest.timeIntervalSinceReferenceDate.isFinite }
}
enum DateLabel: String, Codable, Sendable { case bestBefore, useBy, sellBy, expiration, purchase, warranty, recommended, other }
struct CivilDate: Codable, Equatable, Sendable {
    var year: Int
    var month: Int
    var day: Int
    /// The label's jurisdiction/time zone, preserved across travel.
    var timeZoneID: String

    func start() -> Date? {
        guard let zone = TimeZone(identifier: timeZoneID) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let components = DateComponents(year: year, month: month, day: day)
        guard let date = calendar.date(from: components) else { return nil }
        let check = calendar.dateComponents([.year, .month, .day], from: date)
        return check.year == year && check.month == month && check.day == day ? date : nil
    }
    /// A date-only deadline remains current throughout its labeled day, even on DST days.
    func exclusiveEnd() -> Date? {
        guard let start = start(), let zone = TimeZone(identifier: timeZoneID) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.date(byAdding: .day, value: 1, to: start)
    }
}
struct LifecycleDate: Codable, Equatable, Identifiable, Sendable {
    var id: UUID = UUID()
    var label: DateLabel
    var timestamp: Date? = nil
    var dateOnly: CivilDate? = nil
    var evidence: Evidence
    /// Original text is retained when regional interpretation is ambiguous.
    var rawText: String? = nil
    var deadline: Date? { dateOnly?.exclusiveEnd() ?? timestamp }
}
struct ProductDetails: Codable, Equatable, Sendable {
    var customCategory: String? = nil
    var brand: String? = nil
    var productIdentifier: String? = nil
    var barcode: String? = nil
    var size: String? = nil
    var notes: String? = nil
    var price: Sourced<Double>? = nil
    var currencyCode: String? = nil
    var purchaseDate: Sourced<Date>? = nil
    var categoryEvidence: Evidence = Evidence()
    var safetySensitive: Bool = false
    var privacySensitive: Bool = false
}
enum OpeningState: String, Codable, Sendable { case unknown, unopened, opened }
enum StorageCondition: String, Codable, Sendable { case refrigerated, frozen, roomTemperature, other, unknown }
struct StorageState: Codable, Equatable, Sendable {
    var location: String? = nil
    var condition: StorageCondition = .unknown
    var evidence: Evidence = Evidence()
}
struct Calibration: Codable, Equatable, Sendable {
    var at: Date
    var quantity: Sourced<ValueRange>
}
struct ConsumptionPeriod: Codable, Equatable, Sendable {
    var durationDays: Double
    var initialQuantity: Double?
    var unit: String?
}
struct ConsumptionData: Codable, Equatable, Sendable {
    var initial: Sourced<Double>? = nil
    var remaining: Sourced<ValueRange>? = nil
    var measured: Sourced<Double>? = nil
    var unit: String? = nil
    /// Units per elapsed day. A range always remains an estimate.
    var ratePerDay: Sourced<ValueRange>? = nil
    var lastCalibration: Date? = nil
    var calibrations: [Calibration] = []
    var periodStartedAt: Date? = nil
    var completedPeriods: [ConsumptionPeriod] = []
    var completedPeriodsDays: [Double] { completedPeriods.map(\.durationDays) }
    var habitEpoch: UUID = UUID()
}
struct UsageData: Codable, Equatable, Sendable {
    var accumulated: Sourced<Double>? = nil
    /// Recorded increments do not establish lifetime usage when the starting total was unknown.
    var baselineKnown: Bool = false
    var referenceLimit: Sourced<Double>? = nil
    var unit: String? = nil
    var manufacturerRecommendation: String? = nil
}
struct RecurrenceData: Codable, Equatable, Sendable {
    var intervalDays: Sourced<Int>? = nil
    var lastCompleted: Sourced<Date>? = nil
    var timeZoneID: String? = nil
    var manufacturerRecommendation: String? = nil
    var reminder: LifecycleDate? = nil
    var useCompletionHistory: Bool? = nil
    var completionDates: [Date]? = nil
}
enum LifecycleEventKind: String, Codable, Sendable {
    case completed, confirmedPresent
    case opened, storageChanged, frozen, thawed, calibrated, quantityAdjusted, partiallyConsumed
    case consumed, discarded, replenished, usageAdded, cycleCompleted, corrected, merged, predictionReset
}
struct LifecycleEvent: Codable, Equatable, Identifiable, Sendable {
    var id: UUID = UUID()
    var at: Date
    var kind: LifecycleEventKind
    var detail: String? = nil
    var relatedItemID: UUID? = nil
    var storage: StorageState? = nil
    var quantity: Sourced<ValueRange>? = nil
    var usageDelta: Sourced<Double>? = nil
    var unit: String? = nil
    var observedDurationDays: Double? = nil
    var initialQuantity: Sourced<Double>? = nil
}
/// Grouped value data, encoded once per item. Legacy scalar columns remain migration-compatible.
struct LifecycleRecord: Codable, Equatable, Sendable {
    var version: Int = 2
    var revision: Int = 0
    var updatedAt: Date? = nil
    var kind: LifeBarType? = nil
    var product = ProductDetails()
    var dates: [LifecycleDate] = []
    var estimatedDateRange: Sourced<DateRange>? = nil
    var openingState: OpeningState = .unknown
    var openedAt: Sourced<Date>? = nil
    var storage = StorageState()
    var consumption = ConsumptionData()
    var usage = UsageData()
    var recurrence = RecurrenceData()
    var events: [LifecycleEvent] = []
    var completion: CompletionObservation? = nil
    var lastSeenAt: Sourced<Date>? = nil
    var afterOpeningDays: Sourced<Int>? = nil
}
enum CompletionOutcome: String, Codable, Sendable { case usedUp, noLongerPresent }
struct CompletionObservation: Codable, Equatable, Sendable {
    var recordedAt: Date
    /// nil means it was found gone on return; no historical completion instant is invented.
    var happenedAt: Sourced<Date>?
    var outcome: CompletionOutcome? = nil
}
extension LifecycleRecord {
    var primaryType: PrimaryLifecycleType? {
        switch kind {
        case .expiry: .expiry
        case .cycle: .cycle
        case .consumption: dates.isEmpty ? .cycle : .expiry
        case .usage: dates.isEmpty ? nil : .expiry
        case nil: dates.isEmpty ? nil : .expiry
        }
    }
}

/// No heuristic interpretation of ambiguous regional dates. A UI/OCR adapter can offer choices.
enum LabelDateParser {
    static func isoDate(_ text: String, timeZoneID: String) -> CivilDate? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) else { return nil }
        let value = CivilDate(year: y, month: m, day: d, timeZoneID: timeZoneID)
        return value.start() == nil ? nil : value
    }
}

extension LifecycleRecord {
    var allEvidence: [Evidence] {
        var values = [product.categoryEvidence, storage.evidence]
        values += dates.map(\.evidence)
        values += [product.purchaseDate?.evidence, product.price?.evidence, estimatedDateRange?.evidence,
                   openedAt?.evidence, lastSeenAt?.evidence, completion?.happenedAt?.evidence, afterOpeningDays?.evidence, recurrence.reminder?.evidence, consumption.initial?.evidence, consumption.remaining?.evidence,
                   consumption.measured?.evidence, consumption.ratePerDay?.evidence, usage.accumulated?.evidence,
                   usage.referenceLimit?.evidence, recurrence.intervalDays?.evidence, recurrence.lastCompleted?.evidence].compactMap { $0 }
        values += consumption.calibrations.map { $0.quantity.evidence }
        for event in events {
            values += [event.storage?.evidence, event.quantity?.evidence, event.usageDelta?.evidence, event.initialQuantity?.evidence].compactMap { $0 }
        }
        return values
    }
}
