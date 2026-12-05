import Foundation

extension TrackedItem {
    static let secondsPerDay: TimeInterval = 86_400
    /// Legacy helpers remain available to Phase 1 callers. New UI uses `assessment(at:)`.
    var totalLifespan: TimeInterval { max(expiryDate.timeIntervalSince(createdAt), 1) }
    func assessment(at now: Date = .now, calendar: Calendar = .current) throws -> LifecycleAssessment {
        LifecycleEngine.evaluate(try lifecycleRecord(), createdAt: createdAt, at: now, calendar: calendar)
    }
    /// Optional: unknown/estimated ranges are never replaced with a fabricated percentage.
    func hpPercentage(at now: Date = .now) -> Double? {
        if lifecycleData != nil {
            do {
                let result = try assessment(at: now)
                guard let progress = result.progress, progress.lower == progress.upper else { return nil }
                return progress.lower
            } catch { return nil }
        }
        return max(0, min(1, expiryDate.timeIntervalSince(now) / totalLifespan))
    }
    var hpPercentage: Double? { hpPercentage() }
    func hpLevel(at now: Date = .now) -> HPLevel? {
        if isFrozen { return .frozen }
        return hpPercentage(at: now).map { HPLevel(percentage: $0, isFrozen: false) }
    }
    func remainingDays(at now: Date = .now, calendar: Calendar = .current) -> Int? {
        let deadline: Date
        if lifecycleData != nil {
            do {
                guard let date = try assessment(at: now, calendar: calendar).deadlineRange?.earliest else { return nil }
                deadline = date
            } catch { return nil }
        } else { deadline = expiryDate }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: deadline)).day
    }
    func isExpired(at now: Date = .now) -> Bool {
        if lifecycleData != nil {
            do {
                let record = try lifecycleRecord()
                guard record.kind == .expiry, let deadline = try assessment(at: now).deadlineRange?.latest else { return false }
                return deadline <= now
            } catch { return false }
        }
        return lifeBarType == .expiry && expiryDate <= now
    }
    func lifeBarStatus(at now: Date = .now) -> LifeBarStatus {
        guard let percentage = hpPercentage(at: now) else { return .unknown }
        if lifeBarType != .expiry { return percentage <= HPLevel.healthyThreshold ? .attention : .healthy }
        if percentage <= 0 { return .expired }
        if percentage < HPLevel.criticalThreshold { return .expiringSoon }
        if percentage <= HPLevel.healthyThreshold { return .attention }
        return .healthy
    }
    func remainingLabel(at now: Date = .now) -> String {
        if lifecycleData != nil {
            do { return try assessment(at: now).message }
            catch { return "Saved information needs review." }
        }
        if isFrozen { return "Frozen. Check storage guidance." }
        if isExpired(at: now) { return "Recorded date reached" }
        guard let days = remainingDays(at: now) else { return "Usage period not yet determined" }
        return days <= 0 ? "Recorded date: today" : "Recorded date in \(days) days"
    }
    func daysLived(until end: Date? = nil) -> Int {
        max(0, Calendar.current.dateComponents([.day], from: createdAt, to: end ?? resolvedAt ?? .now).day ?? 0)
    }
}
extension Array where Element == TrackedItem {
    /// Explicit attention view only, sorted by meaningful dates, never by a fabricated low percentage.
    func sortedByUrgency(at now: Date = .now) -> [TrackedItem] {
        sorted {
            let a = $0.remainingDays(at: now) ?? Int.max, b = $1.remainingDays(at: now) ?? Int.max
            return a == b ? $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending : a < b
        }
    }
}
