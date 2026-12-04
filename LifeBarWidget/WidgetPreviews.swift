import WidgetKit
import SwiftUI
import Foundation

private enum WidgetPreviewData {
    static func entry(theme: WidgetTheme) -> LifeBarEntry {
        let now = Date.now
        let items = ["Milk", "Spinach", "Filter"].enumerated().map { index, name in
            WidgetItem(id: UUID(), name: name, start: now.addingTimeInterval(-6 * 86400),
                end: now.addingTimeInterval(Double(index) * 3600), frozenAt: nil, lifecycle: index == 2 ? .cycle : .expiry,
                dateBadge: index == 2 ? "Cycle due · estimated" : "Estimated expiry", storageLocation: "Fridge",
                quantity: 1, estimatedValue: 0, isSample: true, remainingHP: 0, daysLeft: 0)
        }
        return LifeBarEntry(date: now, snapshot: WidgetSnapshot(items: items, theme: theme, at: now), pendingIDs: [], shared: true)
    }
}
#Preview("Minimalist · Small", as: .systemSmall) { LifeBarUrgentWidget() } timeline: {
    WidgetPreviewData.entry(theme: .minimalist)
}
#Preview("Retro Pixel · Small", as: .systemSmall) { LifeBarUrgentWidget() } timeline: {
    WidgetPreviewData.entry(theme: .pixel)
}
#Preview("Minimalist · Medium", as: .systemMedium) { LifeBarUrgentWidget() } timeline: {
    WidgetPreviewData.entry(theme: .minimalist)
}
#Preview("Retro Pixel · Medium", as: .systemMedium) { LifeBarUrgentWidget() } timeline: {
    WidgetPreviewData.entry(theme: .pixel)
}
