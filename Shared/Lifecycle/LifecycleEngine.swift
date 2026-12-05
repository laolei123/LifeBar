import Foundation

struct LifecycleAssessment: Equatable, Sendable {
    var progress: ValueRange? = nil
    var verification: Verification = .unknown
    var deadlineRange: DateRange? = nil
    var needsAttention: Bool = false
    var message: String = "Saved. Usage period not yet determined."
    /// Remaining progress never represents a food/product safety guarantee.
    var safetyNotice: String? = nil
}

enum LifecycleEngine {
    static func evaluate(_ record: LifecycleRecord, createdAt: Date, at now: Date,
                         calendar: Calendar = .current) -> LifecycleAssessment {
        var result = LifecycleAssessment()
        switch record.kind {
        case .expiry:
            // Sell-by and purchase dates are not consumer expiry deadlines.
            let dates = record.dates.filter {
                [.bestBefore, .useBy, .expiration, .warranty].contains($0.label) &&
                    $0.evidence.verification != .needsConfirmation && $0.evidence.verification != .unknown
            }
            if let date = dates.filter({ $0.deadline != nil }).min(by: { ($0.deadline ?? .distantFuture) < ($1.deadline ?? .distantFuture) }),
               let deadline = date.deadline {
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
                    case .bestBefore: result.message = "Best-before date reached. Check quality and storage guidance."
                    default: result.message = "Recorded expiration date reached. Check the original information."
                    }
                } else {
                    result.message = result.verification == .verified ? "Product date recorded." : "Estimated period. Check the product label."
                }
            } else if let estimate = record.estimatedDateRange {
                result.verification = .estimated
                result.deadlineRange = estimate.value
                result.needsAttention = estimate.value.earliest <= now.addingTimeInterval(2 * 86_400)
                result.message = "Estimated window; check the product information."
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
        case .consumption:
            let data = record.consumption
            if let measured = data.measured, measured.evidence.permitsVerified, data.lastCalibration == now,
               let initial = data.initial?.value, initial > 0, data.initial?.evidence.permitsVerified == true {
                let fraction = clamp(measured.value / initial)
                result.progress = ValueRange(lower: fraction, upper: fraction)
                result.verification = .verified
                result.message = "Last measured quantity; usage since then is unknown."
            } else if let remaining = data.remaining, let initial = data.initial?.value, initial > 0,
                      data.lastCalibration == now {
                result.progress = ValueRange(lower: clamp(remaining.value.lower / initial), upper: clamp(remaining.value.upper / initial))
                result.verification = .estimated
                result.message = "Approximate quantity from your last check."
            }
            // Never extrapolate an exact remaining percentage from elapsed time.
            if let rate = data.ratePerDay?.value, rate.lower > 0, rate.isValid,
               let amount = data.remaining?.value, let anchor = data.lastCalibration ?? data.periodStartedAt {
                let range = DateRange(earliest: anchor.addingTimeInterval(amount.lower / rate.upper * 86_400),
                                      latest: anchor.addingTimeInterval(amount.upper / rate.lower * 86_400))
                if range.isValid && range.earliest >= .distantPast && range.latest <= .distantFuture {
                    result.deadlineRange = range
                    result.verification = .estimated
                    result.needsAttention = range.earliest <= now.addingTimeInterval(3 * 86_400)
                    result.message = "Estimated replenishment window."
                }
            } else if !record.product.safetySensitive, let anchor = data.periodStartedAt,
                      let duration = ConsumptionLearning.durationRange(periods: ConsumptionLearning.comparableDurations(data: data)) {
                result.deadlineRange = DateRange(earliest: anchor.addingTimeInterval(duration.lower * 86_400),
                                                latest: anchor.addingTimeInterval(duration.upper * 86_400))
                result.verification = .estimated
                result.needsAttention = (result.deadlineRange?.earliest ?? .distantFuture) <= now.addingTimeInterval(3 * 86_400)
                result.message = "Estimated replenishment window from previous completions."
            }
        case .usage:
            if record.usage.baselineKnown, let used = record.usage.accumulated?.value, let limit = record.usage.referenceLimit?.value, limit > 0,
               let usageVerification = record.usage.accumulated?.evidence.verification,
               let limitVerification = record.usage.referenceLimit?.evidence.verification,
               [.verified, .estimated].contains(usageVerification), [.verified, .estimated].contains(limitVerification) {
                let remaining = clamp(1 - used / limit)
                result.progress = ValueRange(lower: remaining, upper: remaining)
                result.verification = usageVerification == .verified && limitVerification == .verified ? .verified : .estimated
                result.needsAttention = used >= limit
                result.message = used >= limit ? "Reference usage reached. Consider a routine check." : "Usage relative to your reference."
                result.safetyNotice = "A reference limit is not a guaranteed safety threshold."
            }
        case .cycle:
            if let days = record.recurrence.intervalDays?.value, days > 0,
               let intervalEvidence = record.recurrence.intervalDays?.evidence,
               let completionEvidence = record.recurrence.lastCompleted?.evidence,
               [.verified, .estimated].contains(intervalEvidence.verification),
               [.verified, .estimated].contains(completionEvidence.verification),
               let last = record.recurrence.lastCompleted?.value {
                var local = calendar
                if let id = record.recurrence.timeZoneID, let zone = TimeZone(identifier: id) { local.timeZone = zone }
                if let next = local.date(byAdding: .day, value: days, to: last) {
                    result.deadlineRange = DateRange(earliest: next, latest: next)
                    let intervalStatus = record.recurrence.intervalDays?.evidence.verification ?? .unknown
                    let completionStatus = record.recurrence.lastCompleted?.evidence.verification ?? .unknown
                    result.verification = intervalStatus == .verified && completionStatus == .verified ? .verified : .estimated
                    let fraction = clamp(next.timeIntervalSince(now) / max(next.timeIntervalSince(last), 1))
                    result.progress = ValueRange(lower: fraction, upper: fraction)
                    result.needsAttention = next <= now
                    result.message = next <= now ? "Time for a routine check." : "Next routine is recorded."
                }
            }
        case nil: break
        }
        if record.product.safetySensitive && result.deadlineRange == nil {
            result.message = "Check verified product instructions before use."
            result.safetyNotice = "No universal replacement interval applies to this product."
        }
        return result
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
