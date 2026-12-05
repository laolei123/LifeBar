import Foundation

struct LifecycleAssessment: Equatable, Sendable {
    var progress: ValueRange? = nil
    var verification: Verification = .unknown
    var deadlineRange: DateRange? = nil
    var dateMeaning: String? = nil
    var dateBadge: String? = nil
    var needsAttention: Bool = false
    var message: String = "Saved. Add a date whenever it is useful."
    /// Remaining progress never represents a food/product safety guarantee.
    var safetyNotice: String? = nil
}

enum LifecycleEngine {
    static func evaluate(_ record: LifecycleRecord, createdAt: Date, at now: Date,
                         calendar: Calendar = .current) -> LifecycleAssessment {
        var result = LifecycleAssessment()
        switch record.primaryType {
        case .expiry:
            // Sell-by and purchase dates are not consumer expiry deadlines.
            let dates = record.dates.filter {
                ([.bestBefore, .useBy, .expiration, .warranty].contains($0.label) || ($0.label == .recommended && $0.evidence.source == .user)) &&
                    $0.evidence.verification != .needsConfirmation && $0.evidence.verification != .unknown
            }
            if let date = dates.filter({ $0.deadline != nil }).min(by: { ($0.deadline ?? .distantFuture) < ($1.deadline ?? .distantFuture) }),
               let deadline = date.deadline {
                result.dateBadge = badge(date)
                result.dateMeaning = [.printedProduct, .manufacturer, .barcode].contains(date.evidence.source) ? "Product date" :
                    (date.evidence.verification == .estimated ? "Estimated date" : "Your date")
                result.verification = date.evidence.verification
                result.deadlineRange = DateRange(earliest: deadline, latest: deadline)
                let duration = deadline.timeIntervalSince(createdAt)
                if duration > 0 {
                    let fraction = clamp(deadline.timeIntervalSince(now) / duration)
                    result.progress = ValueRange(lower: fraction, upper: fraction)
                }
                result.needsAttention = deadline <= now || (calendar.dateComponents([.day], from: now, to: deadline).day ?? 0) <= 2
                if deadline <= now {
                    switch date.label {
                    case .useBy: result.message = "Use-by date reached. Follow the product's safety instructions."
                    case .recommended: result.message = "Your reminder date reached."
                    case .bestBefore: result.message = "Best-before date reached. Check quality and storage guidance."
                    default: result.message = "Recorded expiration date reached. Check the original information."
                    }
                } else {
                    result.message = result.verification == .verified ? "Product date recorded." : "Estimated period. Check the product label."
                }
            } else if let estimate = record.estimatedDateRange {
                result.dateMeaning = "Estimated window"
                result.verification = .estimated
                result.deadlineRange = estimate.value
                result.progress = timeRange(estimate.value, from: createdAt, at: now)
                result.needsAttention = estimate.value.earliest <= now.addingTimeInterval(2 * 86_400)
                result.message = "Estimated window; check the product information."
            }
            if let opening = record.openedAt, let period = record.afterOpeningDays,
               opening.evidence.permitsVerified, [.verified, .estimated].contains(period.evidence.verification),
               let deadline = calendar.date(byAdding: .day, value: period.value, to: opening.value),
               result.deadlineRange.map({ deadline < $0.earliest }) ?? true {
                result.deadlineRange = DateRange(earliest: deadline, latest: deadline)
                result.dateBadge = nil
                result.verification = period.evidence.permitsVerified ? .verified : .estimated
                result.dateMeaning = result.verification == .estimated ? "Estimated opening period" : "After opening"
                let span = deadline.timeIntervalSince(opening.value)
                if span > 0 { let value = clamp(deadline.timeIntervalSince(now) / span); result.progress = ValueRange(lower: value, upper: value) }
                result.needsAttention = deadline <= now.addingTimeInterval(2 * 86_400)
                result.message = deadline <= now ? "Opening period reached. Check the product instructions." : "Opening period recorded."
            }
            if result.deadlineRange == nil && record.dates.contains(where: { $0.evidence.verification == .needsConfirmation }) {
                result.message = "Date needs confirmation. Check the original label."
                result.needsAttention = true
            }
            result.safetyNotice = "A LifeBar does not determine whether a product is safe to use."
            if record.storage.condition == .frozen {
                result.progress = nil
                result.message = result.deadlineRange == nil && !result.needsAttention ? "Frozen. Check applicable storage guidance." :
                    "\(result.message) Frozen storage does not override the label."
                // A known date reaching its deadline is still surfaced; freezing never hides it.
            }
        case .cycle:
            if let reminder = record.recurrence.reminder, let deadline = reminder.dateOnly?.start() ?? reminder.timestamp,
               [.verified, .estimated].contains(reminder.evidence.verification) {
                result.deadlineRange = DateRange(earliest: deadline, latest: deadline)
                result.verification = reminder.evidence.verification
                result.dateMeaning = "Your reminder"
                result.dateBadge = badge(reminder)
                let span = deadline.timeIntervalSince(createdAt)
                if span > 0 { let value = clamp(deadline.timeIntervalSince(now) / span); result.progress = ValueRange(lower: value, upper: value) }
                result.needsAttention = deadline <= now
                result.message = deadline <= now ? "Ready for your next routine." : "Your reminder is set."
            } else if let estimate = record.estimatedDateRange {
                result.deadlineRange = estimate.value
                result.verification = .estimated
                result.progress = timeRange(estimate.value, from: createdAt, at: now)
                result.dateMeaning = "Estimated reminder window"
                result.message = "Estimated timing; adjust whenever you need."
                result.needsAttention = estimate.value.earliest <= now.addingTimeInterval(3 * 86_400)
            } else if let days = record.recurrence.intervalDays?.value, days > 0,
               let intervalEvidence = record.recurrence.intervalDays?.evidence,
               let completionEvidence = record.recurrence.lastCompleted?.evidence,
               [.verified, .estimated].contains(intervalEvidence.verification),
               [.verified, .estimated].contains(completionEvidence.verification),
               let last = record.recurrence.lastCompleted?.value {
                var local = calendar
                if let id = record.recurrence.timeZoneID, let zone = TimeZone(identifier: id) { local.timeZone = zone }
                if let next = local.date(byAdding: .day, value: days, to: last) {
                    result.dateMeaning = "Recommended next action"
                    result.deadlineRange = DateRange(earliest: next, latest: next)
                    let intervalStatus = record.recurrence.intervalDays?.evidence.verification ?? .unknown
                    let completionStatus = record.recurrence.lastCompleted?.evidence.verification ?? .unknown
                    result.verification = intervalStatus == .verified && completionStatus == .verified ? .verified : .estimated
                    let fraction = clamp(next.timeIntervalSince(now) / max(next.timeIntervalSince(last), 1))
                    result.progress = ValueRange(lower: fraction, upper: fraction)
                    result.needsAttention = next <= now
                    result.message = next <= now ? "Time for a routine check." : "Next routine is recorded."
                }
            } else if record.recurrence.useCompletionHistory == true, !record.product.safetySensitive,
                      let dates = record.recurrence.completionDates, let anchor = dates.max(),
                      let window = CompletionTiming.window(completions: dates, anchor: anchor) {
                result.deadlineRange = window
                result.verification = .estimated
                result.progress = timeRange(window, from: anchor, at: now)
                result.dateMeaning = "Estimated replenishment window"
                result.message = "Based on previous completions; timing may vary."
                result.needsAttention = window.earliest <= now.addingTimeInterval(3 * 86_400)
            }
        case nil: break
        }
        if record.product.safetySensitive && result.deadlineRange == nil {
            result.message = "Check verified product instructions before use."
            result.safetyNotice = "No universal replacement interval applies to this product."
        }
        return result
    }
    private static func timeRange(_ window: DateRange, from start: Date, at now: Date) -> ValueRange? {
        guard window.isValid, window.latest > start else { return nil }
        let lower = window.earliest > start ? clamp(window.earliest.timeIntervalSince(now) / window.earliest.timeIntervalSince(start)) : 0
        let upper = clamp(window.latest.timeIntervalSince(now) / window.latest.timeIntervalSince(start))
        return ValueRange(lower: min(lower, upper), upper: upper)
    }
    private static func badge(_ date: LifecycleDate) -> String? {
        if let civil = date.dateOnly, let start = civil.start(), let zone = TimeZone(identifier: civil.timeZoneID) {
            let formatter = DateFormatter()
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.timeZone = zone
            formatter.dateStyle = .medium
            formatter.timeStyle = .none
            return formatter.string(from: start)
        }
        return date.timestamp?.formatted(date: .abbreviated, time: .omitted)
    }
    private static func clamp(_ value: Double) -> Double { max(0, min(1, value)) }
}

extension LifecycleRecord {
    static func legacy(kind: LifeBarType?, createdAt: Date, expiry: Date, cycleDays: Int) -> LifecycleRecord {
        var value = LifecycleRecord(kind: kind)
        // Phase 1 did not distinguish printed versus preset-derived dates. Never upgrade them to verified.
        let evidence = Evidence(source: .legacy, verification: .needsConfirmation, reference: "Phase 1 date; provenance unavailable")
        let stableID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))
        value.consumption.habitEpoch = stableID
        value.dates = [LifecycleDate(id: stableID, label: .expiration, timestamp: expiry, evidence: evidence)]
        if kind == .cycle {
            value.recurrence.intervalDays = Sourced(value: cycleDays, evidence: Evidence(source: .legacy, verification: .estimated))
            value.recurrence.lastCompleted = Sourced(value: createdAt, evidence: Evidence(source: .legacy, verification: .estimated))
        }
        return value
    }
}
