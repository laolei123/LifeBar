import XCTest
import SwiftData
@testable import LifeBar

@MainActor
final class ShareCardTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_767_225_600) // 2026-01-01 UTC
    private func calendar() -> Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return value
    }
    private func record(status: ItemStatus = .consumed, day: Int = 5, price: Double = 8, sample: Bool = false, id: UUID = UUID()) -> HistoryRecord {
        let item = TrackedItem(id: id, name: "Strawberries", category: .food, icon: "berries", createdAt: start,
            expiryDate: start.addingDays(10), cycleDays: 10, estimatedPrice: price, status: status,
            resolvedAt: start.addingDays(day), isSample: sample)
        return HistoryRecord(id: UUID(), item: ItemSnapshot(item))
    }
    func testVictoryUsesRecordedTimeHPAndUtilizedValue() throws {
        let value = try XCTUnwrap(ShareCardPayload.item(record(), calendar: calendar()))
        XCTAssertEqual(value.template, .victory)
        XCTAssertEqual(value.title, "VICTORY!")
        XCTAssertEqual(try XCTUnwrap(value.remainingHP), 0.5, accuracy: 0.00001)
        XCTAssertEqual(value.utilizedValue, 8)
        XCTAssertEqual(value.recordedWaste, 0)
        XCTAssertEqual(value.daysTracked, 5)
        XCTAssertEqual(value.message, "Finished with a little time to spare. Nice move!")
    }
    func testLateCompletionDoesNotClaimTimeToSpare() throws {
        let value = try XCTUnwrap(ShareCardPayload.item(record(day: 12), calendar: calendar()))
        XCTAssertEqual(value.title, "CLEARED")
        XCTAssertEqual(value.remainingHP, 0)
        XCTAssertEqual(value.message, "Checked off. On to the next little win!")
    }
    func testKOExpiredRecordsDaysAndWaste() throws {
        let value = try XCTUnwrap(ShareCardPayload.item(record(status: .discarded, day: 12), calendar: calendar()))
        XCTAssertEqual(value.template, .ko)
        XCTAssertEqual(value.title, "HP 0% · K.O.")
        XCTAssertEqual(value.daysTracked, 12)
        XCTAssertEqual(value.utilizedValue, 0)
        XCTAssertEqual(value.recordedWaste, 8)
        XCTAssertEqual(value.message, "Tracked for 12 days. Next round, fresh plans!")
    }
    func testEarlyDiscardNeverClaimsEmptyHPOrExpiration() throws {
        let value = try XCTUnwrap(ShareCardPayload.item(record(status: .discarded, day: 2), calendar: calendar()))
        XCTAssertEqual(value.title, "K.O. · NEXT ROUND")
        XCTAssertEqual(try XCTUnwrap(value.remainingHP), 0.8, accuracy: 0.00001)
        XCTAssertEqual(value.message, "A change of plans. A little lesson for next time.")
    }
    func testMonthlyRateUsesRecordedOutcomesAndUniqueBatchCount() {
        let batch = UUID()
        let records = [record(price: 3, id: batch), record(status: .discarded, price: 2, id: batch), record(price: 5)]
        let value = ShareCardPayload.monthly(records: records, month: start, calendar: calendar())
        XCTAssertEqual(value.template, .monthly)
        XCTAssertEqual(value.utilizationRate ?? -1, 2.0 / 3.0, accuracy: 0.00001)
        XCTAssertEqual(value.utilizedValue, 8)
        XCTAssertEqual(value.recordedWaste, 2)
        XCTAssertEqual(value.batchCount, 2)
        XCTAssertTrue(value.footnote.contains("3 recorded outcomes"))
        XCTAssertTrue(value.footnote.contains("not cash savings"))
    }
    func testMonthlyExcludesSamplesActiveAndFollowingMonth() {
        let value = ShareCardPayload.monthly(records: [record(sample: true), record(status: .active), record(day: 31)], month: start, calendar: calendar())
        XCTAssertEqual(value.batchCount, 0)
        XCTAssertEqual(value.utilizationRate, 0)
        XCTAssertEqual(value.utilizedValue, 0)
        XCTAssertEqual(value.recordedWaste, 0)
    }
    func testAssetNamesAndBackgroundNamesMatchSlots() {
        XCTAssertEqual(ShareCardPayload.Template.allCases.map(\.artworkName), ["share_art_victory", "share_art_ko", "share_art_monthly"])
        XCTAssertEqual(AppTheme.minimalist.shareBackgroundAssetName, "share_bg_minimalist")
        XCTAssertEqual(AppTheme.pixel.shareBackgroundAssetName, "share_bg_pixel")
        XCTAssertEqual(ShareCardView.exportWidth / ShareCardView.exportHeight, 4.0 / 5.0, accuracy: 0.00001)
    }
    func testHistoryRetainsPausedHPBeforeResolution() throws {
        let container = SharedModelContainer.inMemory()
        let service = ItemOperations(container: container)
        let item = TrackedItem(name: "Berries", category: .food, icon: "berries", lifespanDays: 20, start: start)
        try service.execute(.add(ItemSnapshot(item)), at: start)
        try service.setFrozen(true, id: item.id, at: start.addingDays(5))
        let resolved = try service.execute(.consume(item.id), at: start.addingDays(10))
        let logs = try ModelContext(container).fetch(FetchDescriptor<OperationLog>())
        let history = try HistoryRecord.load(items: resolved, logs: logs)
        let payload = try XCTUnwrap(history.first.flatMap { ShareCardPayload.item($0) })
        XCTAssertEqual(try XCTUnwrap(payload.remainingHP), 0.75, accuracy: 0.00001)
    }
    func testActiveOrMissingResolutionDoesNotGenerateItemCard() {
        XCTAssertNil(ShareCardPayload.item(record(status: .active)))
        var unresolved = record().item; unresolved.resolvedAt = nil
        XCTAssertNil(ShareCardPayload.item(HistoryRecord(id: UUID(), item: unresolved)))
    }
    func testResolutionOffersShareAndUndoClearsActionCard() throws {
        let suite = "ShareCardTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = InventoryViewModel(defaults: defaults)
        model.connect(to: SharedModelContainer.inMemory(), seed: false)
        let item = ItemSnapshot(TrackedItem(name: "Milk", category: .food, icon: "milk", lifespanDays: 7))
        XCTAssertTrue(model.perform(.add(item), message: "Added"))
        XCTAssertNil(model.lastShareCard)
        XCTAssertTrue(model.perform(.consume(item.id), message: "Consumed"))
        XCTAssertEqual(model.lastShareCard?.template, .victory)
        model.undo()
        XCTAssertNil(model.lastShareCard)
    }
}
