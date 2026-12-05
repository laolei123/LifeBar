import SwiftUI

/// One time-based visual per item, shared by every theme. No quantity or numeric HP display.
struct TimeLifeBar: View {
    let assessment: LifecycleAssessment
    let theme: LifeBarTheme
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let range = assessment.progress {
                if theme == .pixel {
                    HStack(spacing: 3) {
                        ForEach(0..<12) { index in
                            Rectangle().fill(Double(index) / 12 < range.lower ? Color.accentColor :
                                (Double(index) / 12 < range.upper ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.14)))
                        }
                    }.frame(height: 8)
                } else {
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.secondary.opacity(0.12))
                            Capsule().fill(Color.accentColor.opacity(0.25)).frame(width: geometry.size.width * CGFloat(range.upper))
                            Capsule().fill(Color.accentColor).frame(width: geometry.size.width * CGFloat(range.lower))
                        }
                    }.frame(height: 8)
                }
            } else {
                RoundedRectangle(cornerRadius: theme == .pixel ? 0 : 8)
                    .fill(Color.secondary.opacity(0.12)).frame(height: 6)
            }
            Text(assessment.message).font(.caption).foregroundStyle(.secondary)
            if let dates = assessment.deadlineRange {
                Text("\(assessment.dateMeaning ?? "Recorded date") · \(assessment.dateBadge ?? dates.earliest.formatted(date: .abbreviated, time: .omitted))" +
                     (dates.latest == dates.earliest ? "" : " – \(dates.latest.formatted(date: .abbreviated, time: .omitted))"))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .opacity(assessment.verification == .estimated ? 0.8 : 1)
        .accessibilityElement(children: .combine)
    }
}
