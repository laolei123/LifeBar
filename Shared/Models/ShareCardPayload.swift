import Foundation

/// Pure value presentation model. No persistence, theme logic or invented outcomes.
struct ShareCardPayload: Identifiable, Equatable, Sendable {
    enum Template: String, CaseIterable, Sendable {
        case victory, ko, monthly
        var artworkName: String {
            switch self {
            case .victory: "share_art_victory"
            case .ko: "share_art_ko"
            case .monthly: "share_art_monthly"
            }
        }
    }
    struct Metric: Equatable, Sendable { let label: String; let value: String }
    let id: String
    let template: Template
    let title: String
    let subject: String
    let message: String
    let metrics: [Metric]
    let footnote: String
    let remainingHP: Double?
    let daysTracked: Int?
    let utilizedValue: Double
    let recordedWaste: Double
    let utilizationRate: Double?
    let batchCount: Int

    static func item(_ record: HistoryRecord, calendar: Calendar = .current) -> ShareCardPayload? {
        let item = record.item
        guard item.status != .active, let end = item.resolvedAt else { return nil }
        let raw = record.progressAtResolution ?? item.progress(at: end)
        let hp = raw.isFinite ? max(0, min(1, raw)) : 0
        let days = max(0, calendar.dateComponents([.day], from: item.createdAt, to: end).day ?? 0)
        let value = item.estimatedPrice.isFinite ? max(0, item.estimatedPrice) : 0
        let victory = item.status == .consumed
        let percent = hp.formatted(.percent.precision(.fractionLength(0)))
        let title = victory ? (hp > 0 ? "VICTORY!" : "CLEARED") : (hp == 0 ? "HP 0% · K.O." : "K.O. · NEXT ROUND")
        let message = victory ? (hp > 0 ? "Finished with a little time to spare. Nice move!" : "Checked off. On to the next little win!")
            : (hp == 0 ? "Tracked for \(days) days. Next round, fresh plans!" : "A change of plans. A little lesson for next time.")
        return ShareCardPayload(id: record.id.uuidString, template: victory ? .victory : .ko,
            title: title, subject: item.name, message: message,
            metrics: [.init(label: victory ? "HP when finished" : "HP when recorded", value: percent),
                .init(label: victory ? "Utilized value" : "Recorded waste", value: value.formatted(.currency(code: "USD"))),
                .init(label: "Days tracked", value: days.formatted())],
            footnote: item.isSample ? "Sample card · demo data" : "Recorded batch value · USD · dates are reminders",
            remainingHP: hp, daysTracked: days, utilizedValue: victory ? value : 0,
            recordedWaste: victory ? 0 : value, utilizationRate: nil, batchCount: 1)
    }

    static func monthly(records: [HistoryRecord], month: Date, calendar: Calendar = .current) -> ShareCardPayload {
        let interval = calendar.dateInterval(of: .month, for: month)
        let items = records.map(\.item).filter {
            guard !$0.isSample, $0.status != .active, let end = $0.resolvedAt, let interval else { return false }
            return end >= interval.start && end < interval.end
        }
        let consumed = items.filter { $0.status == .consumed }.count
        let rate = items.isEmpty ? 0 : Double(consumed) / Double(items.count)
        let count = Set(items.map(\.id)).count
        let values = MonthlyValueSummary(items: items, month: month, calendar: calendar)
        let formatter = DateFormatter(); formatter.calendar = calendar; formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        return ShareCardPayload(id: "monthly-\((interval?.start ?? month).timeIntervalSince1970)-\(calendar.timeZone.identifier)",
            template: .monthly, title: "THE MONTHLY RECEIPT", subject: formatter.string(from: month),
            message: "Small habits. A shelf full of progress.",
            metrics: [.init(label: "Utilization rate", value: rate.formatted(.percent.precision(.fractionLength(0)))),
                .init(label: "Utilized value", value: values.utilized.formatted(.currency(code: "USD"))),
                .init(label: "Recorded waste", value: values.waste.formatted(.currency(code: "USD")))],
            footnote: "\(count) batches · \(items.count) recorded outcomes · samples excluded\nRate = consumed outcomes / recorded outcomes · value is not cash savings",
            remainingHP: nil, daysTracked: nil, utilizedValue: values.utilized, recordedWaste: values.waste,
            utilizationRate: rate, batchCount: count)
    }
}
