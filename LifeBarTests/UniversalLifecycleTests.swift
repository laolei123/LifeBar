import XCTest
@testable import LifeBar

final class UniversalLifecycleTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private var user: Evidence { Evidence(source: .user, verification: .verified, userConfirmed: true) }
    private var estimate: Evidence { Evidence(source: .historical, verification: .estimated) }
    func testNameOnlyHasNoLifecycleOrProgress() throws {
        let item = TrackedItem(name: "Cat food")
        XCTAssertEqual(item.category, .uncategorized)
        XCTAssertNil(item.lifeBarType)
        XCTAssertNil(try item.lifecycleRecord().kind)
        XCTAssertNil(try item.assessment(at: now).progress)
        XCTAssertNil(item.hpPercentage(at: now))
        XCTAssertNil(item.remainingDays(at: now))
    }
    func testEveryLifecycleAllowsUnknownValues() throws {
        for kind in [LifeBarType.expiry, .consumption, .usage, .cycle] {
            let record = LifecycleRecord(kind: kind)
            try LifecycleValidation.validate(record)
            let result = LegacyQuantityEngine.evaluate(record, createdAt: now, at: now)
            XCTAssertNil(result.progress)
            XCTAssertNil(result.deadlineRange)
            XCTAssertFalse(result.needsAttention)
        }
    }
    func testVerifiedExpiryAndEstimateRemainSeparate() throws {
        var record = LifecycleRecord(kind: .expiry)
        let printed = LifecycleDate(label: .bestBefore, timestamp: now.addingDays(10),
            evidence: Evidence(source: .printedProduct, verification: .verified, observedText: "Best before", userConfirmed: true))
        record.dates = [printed]
        record.estimatedDateRange = Sourced(value: DateRange(earliest: now.addingDays(5), latest: now.addingDays(8)), evidence: estimate)
        try LifecycleValidation.validate(record)
        let result = LegacyQuantityEngine.evaluate(record, createdAt: now, at: now.addingDays(5))
        XCTAssertEqual(result.verification, .verified)
        XCTAssertEqual(result.progress?.lower, 0.5)
        XCTAssertEqual(record.dates, [printed])
    }
    func testEstimatedExpiryHasRangeAndNoPrecisePercentage() {
        var record = LifecycleRecord(kind: .expiry)
        record.estimatedDateRange = Sourced(value: DateRange(earliest: now.addingDays(7), latest: now.addingDays(12)), evidence: estimate)
        let result = LegacyQuantityEngine.evaluate(record, createdAt: now, at: now)
        XCTAssertEqual(result.verification, .estimated)
        XCTAssertNil(result.progress)
        XCTAssertEqual(result.deadlineRange?.latest, now.addingDays(12))
    }
    func testUnconfirmedDateDoesNotDriveCountdown() {
        var record = LifecycleRecord(kind: .expiry)
        record.dates = [LifecycleDate(label: .expiration, timestamp: now, evidence: Evidence(source: .legacy, verification: .needsConfirmation))]
        let result = LegacyQuantityEngine.evaluate(record, createdAt: now.addingDays(-1), at: now)
        XCTAssertNil(result.progress)
        XCTAssertNil(result.deadlineRange)
    }
    func testSellByAndPurchaseDatesAreNotExpiry() {
        for label in [DateLabel.sellBy, .purchase] {
            var record = LifecycleRecord(kind: .expiry)
            record.dates = [LifecycleDate(label: label, timestamp: now, evidence: user)]
            XCTAssertNil(LegacyQuantityEngine.evaluate(record, createdAt: now.addingDays(-2), at: now).deadlineRange)
        }
    }
    func testAIConfidenceCannotVerifyPrintedInformation() {
        var record = LifecycleRecord(kind: .expiry)
        record.dates = [LifecycleDate(label: .useBy, timestamp: now, evidence: Evidence(source: .aiEstimate, verification: .verified, ocrQuality: 1, userConfirmed: true))]
        XCTAssertThrowsError(try LifecycleValidation.validate(record))
    }
    func testPrintedDateNeedsObservableTextAndConfirmation() {
        var record = LifecycleRecord(kind: .expiry)
        record.dates = [LifecycleDate(label: .useBy, timestamp: now, evidence: Evidence(source: .printedProduct, verification: .verified, userConfirmed: true))]
        XCTAssertThrowsError(try LifecycleValidation.validate(record))
    }
    func testCivilDateSurvivesDSTAndTravel() throws {
        let civil = CivilDate(year: 2026, month: 3, day: 8, timeZoneID: "America/New_York")
        let start = try XCTUnwrap(civil.start()), end = try XCTUnwrap(civil.exclusiveEnd())
        XCTAssertEqual(end.timeIntervalSince(start), 23 * 3600)
        var record = LifecycleRecord(kind: .expiry)
        record.dates = [LifecycleDate(label: .expiration, dateOnly: civil, evidence: user)]
        var travel = Calendar(identifier: .gregorian)
        travel.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let lastMinute = end.addingTimeInterval(-60)
        XCTAssertGreaterThan(try XCTUnwrap(LegacyQuantityEngine.evaluate(record, createdAt: start, at: lastMinute, calendar: travel).progress?.lower), 0)
        XCTAssertEqual(LegacyQuantityEngine.evaluate(record, createdAt: start, at: end).progress?.lower, 0)
    }
    func testCivilDateFallDSTIsTwentyFiveHours() throws {
        let civil = CivilDate(year: 2026, month: 11, day: 1, timeZoneID: "America/New_York")
        XCTAssertEqual(try XCTUnwrap(civil.exclusiveEnd()).timeIntervalSince(try XCTUnwrap(civil.start())), 25 * 3600)
    }
    func testAmbiguousRegionalDateIsNotGuessed() {
        XCTAssertNil(LabelDateParser.isoDate("03/04/2026", timeZoneID: "UTC"))
        XCTAssertNil(LabelDateParser.isoDate("2026-02-30", timeZoneID: "UTC"))
        XCTAssertNotNil(LabelDateParser.isoDate("2026-03-04", timeZoneID: "UTC"))
        XCTAssertNil(LabelDateParser.isoDate("2026-03-04", timeZoneID: "Invalid/Zone"))
    }
    func testConsumptionDoesNotClaimExactPercentageAfterThirtyDays() {
        var record = LifecycleRecord(kind: .consumption)
        record.consumption.initial = Sourced(value: 100, evidence: user)
        record.consumption.remaining = Sourced(value: ValueRange(lower: 100, upper: 100), evidence: user)
        record.consumption.ratePerDay = Sourced(value: ValueRange(lower: 2, upper: 3), evidence: estimate)
        record.consumption.periodStartedAt = now
        let result = LegacyQuantityEngine.evaluate(record, createdAt: now, at: now.addingDays(30))
        XCTAssertNil(result.progress)
        XCTAssertEqual(result.verification, .estimated)
        XCTAssertEqual(result.deadlineRange?.latest, now.addingDays(50))
    }
    func testMeasuredQuantityIsNotClaimedAsCurrentAfterTimePasses() {
        var record = LifecycleRecord(kind: .consumption)
        record.consumption.initial = Sourced(value: 100, evidence: user)
        record.consumption.measured = Sourced(value: 50, evidence: user)
        record.consumption.lastCalibration = now
        XCTAssertEqual(LegacyQuantityEngine.evaluate(record, createdAt: now, at: now).progress?.lower, 0.5)
        XCTAssertNil(LegacyQuantityEngine.evaluate(record, createdAt: now, at: now.addingDays(1)).progress)
    }
    func testUsageReferenceIsNotSafetyGuarantee() {
        var record = LifecycleRecord(kind: .usage)
        record.usage.accumulated = Sourced(value: 800, evidence: user)
        record.usage.baselineKnown = true
        record.usage.referenceLimit = Sourced(value: 800, evidence: estimate)
        let result = LegacyQuantityEngine.evaluate(record, createdAt: now, at: now)
        XCTAssertEqual(result.progress?.lower, 0)
        XCTAssertTrue(result.needsAttention)
        XCTAssertNotNil(result.safetyNotice)
    }
    func testCycleUsesCalendarIntervalAcrossDST() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let last = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 9)))
        var record = LifecycleRecord(kind: .cycle)
        record.recurrence.intervalDays = Sourced(value: 1, evidence: user)
        record.recurrence.lastCompleted = Sourced(value: last, evidence: user)
        record.recurrence.timeZoneID = calendar.timeZone.identifier
        let result = LegacyQuantityEngine.evaluate(record, createdAt: last, at: last)
        XCTAssertEqual(try XCTUnwrap(result.deadlineRange).earliest.timeIntervalSince(last), 23 * 3600)
    }
    func testQuantityValidationRejectsNegativeNaNAndOverfull() {
        for value in [-1.0, .nan, .infinity] {
            var record = LifecycleRecord(kind: .consumption)
            record.consumption.initial = Sourced(value: value, evidence: user)
            XCTAssertThrowsError(try LifecycleValidation.validate(record))
        }
        var record = LifecycleRecord(kind: .consumption)
        record.consumption.initial = Sourced(value: 1, evidence: user)
        record.consumption.remaining = Sourced(value: ValueRange(lower: 0.5, upper: 1.1), evidence: estimate)
        XCTAssertThrowsError(try LifecycleValidation.validate(record))
    }
    func testPersonalEstimateHasVariationAndRejectsOutlier() throws {
        let range = try XCTUnwrap(ConsumptionLearning.durationRange(periods: [32, 35, 33, 800]))
        XCTAssertLessThan(range.lower, 33)
        XCTAssertGreaterThan(range.upper, 35)
        XCTAssertLessThan(range.upper, 50)
        XCTAssertNil(ConsumptionLearning.durationRange(periods: [32, 35]))
        XCTAssertNil(ConsumptionLearning.rate(initial: nil, periods: [32, 35, 33]))
    }
    func testRecentBehaviorReceivesMoreWeight() throws {
        let earlier = try XCTUnwrap(ConsumptionLearning.durationRange(periods: [20, 20, 20, 30, 30, 30]))
        let reverse = try XCTUnwrap(ConsumptionLearning.durationRange(periods: [30, 30, 30, 20, 20, 20]))
        XCTAssertGreaterThan(earlier.upper + earlier.lower, reverse.upper + reverse.lower)
    }
    func testSafetySensitivePresetsNeverGenerateDates() throws {
        for preset in PresetCatalog.all {
            let item = preset.makeItem(now: now)
            let record = try item.lifecycleRecord()
            XCTAssertTrue(record.dates.isEmpty)
            XCTAssertNil(record.estimatedDateRange)
            XCTAssertNil(item.hpPercentage(at: now))
        }
    }
    func testCorruptOrFutureLifecycleDataIsNotSilentlyReset() throws {
        let item = TrackedItem(name: "Unknown")
        item.lifecycleData = Data("not JSON".utf8)
        XCTAssertThrowsError(try item.lifecycleRecord())
        var future = LifecycleRecord(); future.version = 99
        item.lifecycleData = try JSONEncoder().encode(future)
        XCTAssertThrowsError(try item.lifecycleRecord())
    }
    func testCategoryDoesNotChooseLifecycleType() {
        for category in ItemCategory.allCases {
            let item = TrackedItem(name: "Example", category: category)
            XCTAssertNil(item.lifeBarType)
        }
    }
}

final class StorageGuidanceTests: XCTestCase {
    func testGuidanceRequiresExactProductStorageAndOpeningApplicability() {
        var record = LifecycleRecord(kind: .expiry)
        record.product.productIdentifier = "milk-pasteurized"
        record.storage.condition = .refrigerated
        let guidance = StorageGuidance(productIdentifier: "milk-pasteurized", condition: .refrigerated, opened: true,
            periodDays: ValueRange(lower: 3, upper: 5), sourceReference: "official-resource-record-123")
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let anchor = Sourced(value: now, evidence: Evidence(source: .user, verification: .verified, userConfirmed: true))
        XCTAssertNil(StorageGuidanceResolver.estimate(record: record, guidance: guidance, anchor: anchor))
        record.openingState = .opened
        let estimate = StorageGuidanceResolver.estimate(record: record, guidance: guidance, anchor: anchor)
        XCTAssertEqual(estimate?.evidence.verification, .estimated)
        XCTAssertEqual(estimate?.value.earliest, now.addingDays(3))
        record.storage.condition = .frozen
        XCTAssertNil(StorageGuidanceResolver.estimate(record: record, guidance: guidance, anchor: anchor))
        record.storage.condition = .refrigerated; record.product.productIdentifier = "other-food"
        XCTAssertNil(StorageGuidanceResolver.estimate(record: record, guidance: guidance, anchor: anchor))
    }
    func testSafetySensitiveProductsRejectAutomaticGenericIntervals() {
        var record = LifecycleRecord(kind: .cycle)
        record.product.safetySensitive = true
        record.recurrence.intervalDays = Sourced(value: 30, evidence: Evidence(source: .aiEstimate, verification: .estimated))
        XCTAssertThrowsError(try LifecycleValidation.validate(record))
        record.recurrence.intervalDays = Sourced(value: 30, evidence: Evidence(source: .user, verification: .verified, userConfirmed: true))
        XCTAssertNoThrow(try LifecycleValidation.validate(record))
    }
    func testFrozenUseByWarningIsNotHiddenByCalmCopy() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        var record = LifecycleRecord(kind: .expiry)
        record.dates = [LifecycleDate(label: .useBy, timestamp: now, evidence: Evidence(source: .user, verification: .verified, userConfirmed: true))]
        record.storage.condition = .frozen
        let assessment = LegacyQuantityEngine.evaluate(record, createdAt: now.addingDays(-10), at: now)
        XCTAssertTrue(assessment.needsAttention)
        XCTAssertTrue(assessment.message.contains("Use-by date reached"))
        XCTAssertNil(assessment.progress)
    }
    func testUnavailableGuidanceDoesNotInventAnExpiry() async throws {
        let result = try await UnavailableStorageGuidance().guidance(productIdentifier: "unknown", condition: .unknown, opened: false)
        XCTAssertNil(result)
    }
}

final class UncertaintyRegressionTests: XCTestCase {
    func testUnknownUsageBaselineNeverImpliesRemainingLifetime() {
        var record = LifecycleRecord(kind: .usage)
        record.usage.accumulated = Sourced(value: 8, evidence: Evidence(source: .user, verification: .verified, userConfirmed: true))
        record.usage.referenceLimit = Sourced(value: 800, evidence: Evidence(source: .manufacturer, verification: .estimated))
        let result = LegacyQuantityEngine.evaluate(record, createdAt: .now, at: .now)
        XCTAssertNil(result.progress)
    }
    func testHistoricalOrUnknownSourceCannotBeUpgradedByConfidenceFlag() {
        for source in [DataSource.unknown, .historical, .legacy, .aiEstimate] {
            var record = LifecycleRecord(kind: .consumption)
            record.consumption.initial = Sourced(value: 100, evidence: Evidence(source: source, verification: .verified, userConfirmed: true))
            XCTAssertThrowsError(try LifecycleValidation.validate(record))
        }
    }
    func testNameOnlyDoesNotInventAPriceOrCurrency() throws {
        let record = try TrackedItem(name: "Coffee").lifecycleRecord()
        XCTAssertNil(record.product.price)
        XCTAssertNil(record.product.currencyCode)
    }
}

final class ConsumptionCapacityTests: XCTestCase {
    func testLargerReplacementPackageUsesComparableUnitHistory() throws {
        var data = ConsumptionData()
        data.unit = "g"
        data.initial = Sourced(value: 200, evidence: Evidence(source: .user, verification: .estimated))
        data.completedPeriods = [32, 35, 33].map { ConsumptionPeriod(durationDays: Double($0), initialQuantity: 100, unit: "g") }
        let normalized = ConsumptionLearning.comparableDurations(data: data)
        XCTAssertEqual(normalized, [64, 70, 66])
        let range = try XCTUnwrap(ConsumptionLearning.durationRange(periods: normalized))
        XCTAssertGreaterThan(range.lower, 50)
        data.unit = "kg"
        XCTAssertTrue(ConsumptionLearning.comparableDurations(data: data).isEmpty)
    }
    func testRepeatedUnknownQuantityPeriodsCanEstimateReminderWithoutPercentage() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        var record = LifecycleRecord(kind: .consumption)
        record.consumption.periodStartedAt = start
        record.consumption.completedPeriods = [32, 35, 33].map { ConsumptionPeriod(durationDays: Double($0), initialQuantity: nil, unit: nil) }
        let assessment = LegacyQuantityEngine.evaluate(record, createdAt: start, at: start.addingDays(30))
        XCTAssertNotNil(assessment.deadlineRange)
        XCTAssertNil(assessment.progress)
        XCTAssertEqual(assessment.verification, .estimated)
        XCTAssertTrue(assessment.needsAttention)
    }
}

extension UncertaintyRegressionTests {
    func testAIEstimateRequiresRangeInsteadOfPreciseInventedExpiry() {
        var record = LifecycleRecord(kind: .expiry)
        record.dates = [LifecycleDate(label: .expiration, timestamp: .now, evidence: Evidence(source: .aiEstimate, verification: .estimated))]
        XCTAssertThrowsError(try LifecycleValidation.validate(record))
    }
}
