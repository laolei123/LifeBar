import XCTest
@testable import LifeBar

final class LifeBarDateTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    func testPercentageBoundsAndAllStatusBoundaries() {
        let item = TrackedItem(name: "Milk", category: .food, icon: "food", lifespanDays: 10, start: now)
        XCTAssertEqual(item.hpPercentage(at: now.addingDays(-1)), 1)
        for (elapsed, expected) in [(0.0, LifeBarStatus.healthy), (5, .attention),
                                     (8, .attention), (8.01, .expiringSoon), (10, .expired), (11, .expired)] {
            let date = now.addingTimeInterval(elapsed * TrackedItem.secondsPerDay)
            XCTAssertEqual(item.lifeBarStatus(at: date), expected)
        }
        XCTAssertEqual(item.hpPercentage(at: now.addingDays(11)), 0)
        XCTAssertTrue(item.isExpired(at: now.addingDays(10)))
    }

    func testCalendarLabelsAcrossDSTAndTimeZones() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 12)))
        let item = TrackedItem(name: "Filter", category: .gear, icon: "gear", lifespanDays: 2, start: start)
        XCTAssertEqual(item.expiryDate.timeIntervalSince(start), 48 * 3600)
        XCTAssertEqual(item.hpPercentage(at: start.addingTimeInterval(24 * 3600)), 0.5)
        XCTAssertEqual(item.remainingDays(at: start, calendar: calendar), 2)
        XCTAssertEqual(item.remainingDays(at: item.expiryDate.addingTimeInterval(60), calendar: calendar), 0)
        XCTAssertEqual(item.remainingDays(at: item.expiryDate.addingDays(1), calendar: calendar), -1)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 14 * 3600))
        XCTAssertEqual(item.hpPercentage(at: start.addingTimeInterval(24 * 3600)), 0.5)
        XCTAssertEqual(item.remainingDays(at: start, calendar: calendar), 2)
    }

    func testSameDayExpiryAndZeroDurationAreSafe() {
        let item = TrackedItem(name: "Item", category: .food, icon: "food", createdAt: now,
                               expiryDate: now.addingTimeInterval(60), cycleDays: 0)
        XCTAssertEqual(item.remainingLabel(at: item.expiryDate), "Recorded date reached")
        XCTAssertEqual(item.hpPercentage(at: now.addingTimeInterval(30)), 0.5)
        item.expiryDate = now
        XCTAssertEqual(item.hpPercentage(at: now), 0)
        XCTAssertTrue(item.hpPercentage(at: now)?.isFinite ?? false)
    }
}
