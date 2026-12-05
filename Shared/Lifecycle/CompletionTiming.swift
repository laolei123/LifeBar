import Foundation

/// Optional reminder estimate using dates only. No quantities, stock percentages, or daily events.
enum CompletionTiming {
    static func window(completions: [Date], anchor: Date) -> DateRange? {
        let sorted = Array(Set(completions)).sorted()
        let intervals = zip(sorted, sorted.dropFirst()).map { pair in pair.1.timeIntervalSince(pair.0) / 86_400 }
            .filter { $0.isFinite && $0 >= 1 && $0 <= 3_650 }
        guard intervals.count >= 3 else { return nil }
        let median = intervals.sorted()[intervals.count / 2]
        let typical = intervals.filter { $0 >= median * 0.5 && $0 <= median * 2 }
        guard typical.count >= 3 else { return nil }
        let average = typical.reduce(0, +) / Double(typical.count)
        let margin = max(2, average * 0.2)
        let value = DateRange(earliest: anchor.addingTimeInterval(max(1, average - margin) * 86_400),
                              latest: anchor.addingTimeInterval((average + margin) * 86_400))
        return value.isValid && value.latest <= .distantFuture ? value : nil
    }
}

enum MVPScope {
    enum Failure: Error { case excludedFromMVP }
    static func validateUpdate(before: LifecycleRecord, after: LifecycleRecord) throws {
        guard before.consumption == after.consumption, before.usage == after.usage,
              after.kind == before.kind || after.kind == nil || after.kind == .expiry || after.kind == .cycle else { throw Failure.excludedFromMVP }
    }
    static func validateNewItem(_ item: TrackedItem) throws {
        let record = try item.lifecycleRecord()
        guard record.kind == nil || record.kind == .expiry || record.kind == .cycle,
              record.consumption.initial == nil, record.consumption.remaining == nil,
              record.consumption.measured == nil, record.consumption.ratePerDay == nil,
              record.consumption.unit == nil, record.consumption.lastCalibration == nil,
              record.consumption.calibrations.isEmpty, record.consumption.completedPeriods.isEmpty,
              record.consumption.periodStartedAt == nil, record.usage.accumulated == nil,
              record.usage.referenceLimit == nil, record.usage.unit == nil, !record.usage.baselineKnown
        else { throw Failure.excludedFromMVP }
    }
}
