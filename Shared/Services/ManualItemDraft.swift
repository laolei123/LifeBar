import Foundation

enum ManualTiming: String, CaseIterable, Identifiable {
    case unknown, userDate, estimatedWindow
    var id: String { rawValue }
    var title: String {
        switch self { case .unknown: "No date yet"; case .userDate: "My date or reminder"; case .estimatedWindow: "Estimated window" }
    }
}
/// Shared manual edit rules. Existing manufacturer dates and compatibility data never get dropped by the form.
struct ManualItemDraft {
    var recordedDates: [LifecycleDate] = []
    var name: String
    var type: PrimaryLifecycleType?
    var timing: ManualTiming = .unknown
    var date: Date
    var latest: Date
    var intervalEnabled: Bool = false
    var intervalDays: Int = 30
    var historyEstimates: Bool = false
    private var original: ItemSnapshot?
    private var editableDateID: UUID? = nil

    init(item: ItemSnapshot? = nil, now: Date = .now) throws {
        original = item
        name = item?.name ?? ""
        date = now; latest = now
        type = .expiry
        if let item {
            let record = try item.makeItem().lifecycleRecord()
            type = record.primaryType
            recordedDates = record.dates
            intervalEnabled = record.recurrence.intervalDays != nil
            intervalDays = record.recurrence.intervalDays?.value ?? 30
            historyEstimates = record.recurrence.useCompletionHistory == true
            if let value = record.recurrence.reminder ?? record.dates.first(where: { $0.evidence.source == .user && $0.label == .recommended }), let deadline = value.timestamp ?? value.dateOnly?.start() {
                editableDateID = value.id
                timing = .userDate; date = deadline
            } else if let range = record.estimatedDateRange {
                timing = .estimatedWindow; date = range.value.earliest; latest = range.value.latest
            }
        }
    }
    func snapshot(at now: Date = .now, calendar: Calendar = .current) throws -> ItemSnapshot {
        let item = original?.makeItem() ?? TrackedItem(name: name, createdAt: now)
        item.name = name
        var record = try item.lifecycleRecord()
        let initial = try original.map { try ManualItemDraft(item: $0, now: now) }
        let typeChanged = initial.map { $0.type != type } ?? true
        let timingChanged = initial.map {
            $0.timing != timing || (timing != .unknown && $0.date != date) || (timing == .estimatedWindow && $0.latest != latest)
        } ?? true
        if typeChanged {
            record.kind = type.map { $0 == .expiry ? LifeBarType.expiry : .cycle } ?? (timing == .unknown ? nil : .expiry)
        }
        if timingChanged || typeChanged {
            record.dates.removeAll { $0.id == editableDateID && $0.evidence.source == .user && $0.label == .recommended }
            record.recurrence.reminder = nil
            let previousEstimate = record.estimatedDateRange
            record.estimatedDateRange = nil
            switch timing {
            case .unknown: break
            case .userDate:
                let parts = calendar.dateComponents([.year, .month, .day], from: date)
                guard let year = parts.year, let month = parts.month, let day = parts.day else { throw LifecycleValidation.Failure.invalidValue }
                let label = LifecycleDate(label: .recommended,
                    dateOnly: CivilDate(year: year, month: month, day: day, timeZoneID: calendar.timeZone.identifier),
                    evidence: Evidence(source: .user, verification: .verified, userConfirmed: true))
                if type == .cycle { record.recurrence.reminder = label } else { record.dates.append(label) }
            case .estimatedWindow:
                record.estimatedDateRange = !timingChanged ? previousEstimate : Sourced(
                    value: DateRange(earliest: calendar.startOfDay(for: date), latest: calendar.startOfDay(for: latest)),
                    evidence: Evidence(source: .user, verification: .estimated))
            }
        }
        if type == .cycle {
            if initial?.intervalEnabled != intervalEnabled || (intervalEnabled && initial?.intervalDays != intervalDays) {
                record.recurrence.intervalDays = intervalEnabled ? Sourced(value: intervalDays,
                    evidence: Evidence(source: .user, verification: .verified, userConfirmed: true)) : nil
                record.recurrence.timeZoneID = calendar.timeZone.identifier
            }
            if initial?.historyEstimates != historyEstimates { record.recurrence.useCompletionHistory = historyEstimates }
        }
        try item.setLifecycleRecord(record)
        return ItemSnapshot(item)
    }
}
