import SwiftUI

@MainActor
private struct ShareCardGalleryPreview: View {
    let theme: AppTheme
    var body: some View {
        let now = Date.now
        let end = now.addingDays(4)
        let item = TrackedItem(name: "Weekend strawberries", category: .food, icon: "berries",
            createdAt: now.addingDays(-3), expiryDate: end, cycleDays: 7, estimatedPrice: 4.5,
            status: .consumed, resolvedAt: now)
        let miss = TrackedItem(name: "A change of plans", category: .food, icon: "food",
            createdAt: now.addingDays(-8), expiryDate: now.addingDays(-1), cycleDays: 7,
            status: .discarded, resolvedAt: now)
        let record = HistoryRecord(id: UUID(), item: ItemSnapshot(item))
        ScrollView {
            VStack {
                if let payload = ShareCardPayload.item(record) { ShareCardView(payload: payload, theme: theme) }
                if let payload = ShareCardPayload.item(HistoryRecord(id: UUID(), item: ItemSnapshot(miss))) { ShareCardView(payload: payload, theme: theme) }
                ShareCardView(payload: .monthly(records: [record], month: now), theme: theme)
            }
        }
    }
}
#Preview("Fun Share Cards · Minimalist", traits: .fixedLayout(width: 540, height: 675)) {
    ShareCardGalleryPreview(theme: .minimalist)
}
#Preview("Fun Share Cards · Retro Pixel", traits: .fixedLayout(width: 540, height: 675)) {
    ShareCardGalleryPreview(theme: .pixel)
}
