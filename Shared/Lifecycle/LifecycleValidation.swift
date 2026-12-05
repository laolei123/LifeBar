import Foundation

enum LifecycleValidation {
    enum Failure: Error { case invalidValue, invalidEvidence, unsupportedVersion }
    static func validate(_ record: LifecycleRecord) throws {
        guard record.version == 2 else { throw Failure.unsupportedVersion }
        func validDate(_ date: Date) -> Bool { date >= .distantPast && date <= .distantFuture && date.timeIntervalSinceReferenceDate.isFinite }
        guard record.revision >= 0, record.updatedAt.map(validDate) ?? true else { throw Failure.invalidValue }
        func evidence(_ value: Evidence) throws {
            guard value.ocrQuality.map({ $0.isFinite && (0...1).contains($0) }) ?? true else { throw Failure.invalidEvidence }
            guard value.verification != .verified || value.permitsVerified else { throw Failure.invalidEvidence }
            guard value.source != .aiEstimate || value.verification != .verified else { throw Failure.invalidEvidence }
        }
        func number(_ value: Sourced<Double>?) throws {
            if let value {
                guard value.value.isFinite && value.value >= 0 else { throw Failure.invalidValue }
                try evidence(value.evidence)
            }
        }
        func range(_ value: Sourced<ValueRange>?) throws {
            if let value {
                guard value.value.isValid else { throw Failure.invalidValue }
                try evidence(value.evidence)
            }
        }
        for date in record.dates + [record.recurrence.reminder].compactMap({ $0 }) {
            try evidence(date.evidence)
            guard !(date.timestamp != nil && date.dateOnly != nil),
                  date.timestamp.map(validDate) ?? true,
                  date.dateOnly.map({ $0.start().map(validDate) == true && $0.exclusiveEnd().map(validDate) == true }) ?? true,
                  date.evidence.verification == .unknown || date.evidence.verification == .needsConfirmation || date.deadline != nil
            else { throw Failure.invalidValue }
            if date.evidence.source == .aiEstimate && date.evidence.verification != .needsConfirmation && date.evidence.verification != .unknown {
                throw Failure.invalidEvidence // AI estimates use an explicit range, not a fabricated precise date.
            }
            // AI/heuristic dates cannot become a verified printed label.
            if date.evidence.verification == .verified && date.evidence.source == .printedProduct {
                guard date.evidence.observedText != nil, date.evidence.userConfirmed else { throw Failure.invalidEvidence }
            }
        }
        if let value = record.estimatedDateRange {
            guard value.value.isValid, validDate(value.value.earliest), validDate(value.value.latest), value.evidence.verification == .estimated else { throw Failure.invalidValue }
            try evidence(value.evidence)
        }
        try number(record.product.price)
        try evidence(record.product.categoryEvidence)
        try evidence(record.storage.evidence)
        for date in [record.product.purchaseDate, record.openedAt, record.lastSeenAt, record.completion?.happenedAt].compactMap({ $0 }) {
            guard validDate(date.value) else { throw Failure.invalidValue }
            try evidence(date.evidence)
        }
        if let completion = record.completion {
            guard validDate(completion.recordedAt), completion.happenedAt.map({ $0.value <= completion.recordedAt }) ?? true else { throw Failure.invalidValue }
        }
        if let days = record.afterOpeningDays {
            guard days.value > 0 && days.value <= 36_500 else { throw Failure.invalidValue }
            try evidence(days.evidence)
            if record.product.safetySensitive {
                guard [.user, .manufacturer, .officialGuidance].contains(days.evidence.source) else { throw Failure.invalidEvidence }
            }
        }
        guard record.recurrence.completionDates?.allSatisfy(validDate) ?? true else { throw Failure.invalidValue }
        if record.product.safetySensitive {
            let sources: [DataSource] = [.user, .printedProduct, .manufacturer, .officialGuidance]
            for date in record.dates where date.evidence.verification != .unknown && date.evidence.verification != .needsConfirmation {
                guard sources.contains(date.evidence.source) else { throw Failure.invalidEvidence }
            }
            let recommendations = [record.consumption.ratePerDay?.evidence, record.usage.referenceLimit?.evidence,
                                   record.recurrence.intervalDays?.evidence, record.estimatedDateRange?.evidence].compactMap { $0 }
            guard recommendations.allSatisfy({ sources.contains($0.source) }) else { throw Failure.invalidEvidence }
        }
        let c = record.consumption
        try number(c.initial); try number(c.measured)
        try range(c.remaining); try range(c.ratePerDay)
        for calibration in c.calibrations {
            guard validDate(calibration.at) else { throw Failure.invalidValue }
            try range(calibration.quantity)
        }
        if let remaining = c.remaining?.value, let initial = c.initial?.value {
            guard remaining.upper <= initial else { throw Failure.invalidValue }
        }
        if let measured = c.measured?.value, let initial = c.initial?.value, measured > initial { throw Failure.invalidValue }
        guard c.completedPeriods.allSatisfy({ $0.durationDays.isFinite && $0.durationDays > 0 && ($0.initialQuantity.map { $0.isFinite && $0 >= 0 } ?? true) }),
              c.lastCalibration.map(validDate) ?? true,
              c.periodStartedAt.map(validDate) ?? true
        else { throw Failure.invalidValue }
        try number(record.usage.accumulated); try number(record.usage.referenceLimit)
        if let limit = record.usage.referenceLimit { guard limit.value > 0 else { throw Failure.invalidValue } }
        if let completion = record.recurrence.lastCompleted { try evidence(completion.evidence) }
        if let interval = record.recurrence.intervalDays {
            guard interval.value > 0 && interval.value <= 36_500 else { throw Failure.invalidValue }
            try evidence(interval.evidence)
        }
        guard record.recurrence.lastCompleted.map({ validDate($0.value) }) ?? true,
              record.recurrence.timeZoneID.map({ TimeZone(identifier: $0) != nil }) ?? true,
              record.events.allSatisfy({ validDate($0.at) }) else { throw Failure.invalidValue }
    }
}

/// Only guidance with matching applicability may generate a recommendation. No bundled durations are authoritative.
struct StorageGuidance: Sendable {
    var productIdentifier: String
    var condition: StorageCondition
    var opened: Bool
    var periodDays: ValueRange
    var sourceReference: String
}
protocol FoodStorageGuidanceProviding: Sendable {
    func guidance(productIdentifier: String, condition: StorageCondition, opened: Bool) async throws -> StorageGuidance?
}
/// Offline/no dataset installed: explicitly unknown, including safety-sensitive products.
struct UnavailableStorageGuidance: FoodStorageGuidanceProviding {
    func guidance(productIdentifier: String, condition: StorageCondition, opened: Bool) async throws -> StorageGuidance? { nil }
}

enum StorageGuidanceResolver {
    /// No product matching by fuzzy name and no silent unopened assumption. FoodKeeper download/integration is future work.
    static func estimate(record: LifecycleRecord, guidance: StorageGuidance, anchor: Sourced<Date>) -> Sourced<DateRange>? {
        guard anchor.evidence.permitsVerified, !record.product.safetySensitive, record.kind == .expiry || record.kind == .consumption,
              record.product.productIdentifier == guidance.productIdentifier,
              record.storage.condition != .unknown, record.storage.condition == guidance.condition,
              record.openingState != .unknown, (record.openingState == .opened) == guidance.opened,
              guidance.periodDays.isValid, !guidance.sourceReference.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let range = DateRange(earliest: anchor.value.addingTimeInterval(guidance.periodDays.lower * 86_400),
                              latest: anchor.value.addingTimeInterval(guidance.periodDays.upper * 86_400))
        guard range.isValid, range.earliest >= .distantPast, range.latest <= .distantFuture else { return nil }
        return Sourced(value: range, evidence: Evidence(source: .officialGuidance, verification: .estimated, reference: guidance.sourceReference))
    }
}
