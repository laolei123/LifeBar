import Foundation

extension WidgetItem {
    init(_ item: ItemSnapshot, at date: Date = .now) {
        id = item.id; name = item.name; start = item.createdAt; end = item.expiryDate
        frozenAt = item.isFrozen ? item.frozenAt : nil
        lifecycle = item.lifeBarType == .cycle ? .cycle : .expiry
        dateBadge = item.dateBadge; storageLocation = item.storageLocationRaw
        quantity = item.quantity; estimatedValue = item.estimatedPrice; isSample = item.isSample
        remainingHP = item.progress(at: date)
        daysLeft = LifeBarClock.daysLeft(end: item.expiryDate, reference: frozenAt ?? date)
    }
}
extension AppTheme {
    var widgetTheme: WidgetTheme { self == .pixel ? .pixel : .minimalist }
}
