import XCTest
import SwiftData
@testable import LifeBar

@MainActor
final class MVPSimplificationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var user: Evidence { Evidence(source: .user, verification: .verified, userConfirmed: true) }
    private func read(_ container: ModelContainer) throws -> [ItemSnapshot] {
        try ModelContext(container).fetch(FetchDescriptor<TrackedItem>()).map(ItemSnapshot.init)
    }
    private func seededInventory(_ container: ModelContainer) throws -> [ItemSnapshot] {
        let plan = try LocalCommandParser.proposal(text: "I bought milk, two tomatoes, blueberries, and a new face cream.", inventory: [], requestID: UUID(), at: now)
        // Explicit inventory fixture, not a purchase-to-stock product behavior.
        let commands: [ItemOperations.Command] = try plan.intents.map { .add(try XCTUnwrap($0.item)) }
        return try ItemOperations(container: container).executeBatch(commands, at: now)
    }
    func testOnlyTwoSelectableEngines() { XCTAssertEqual(PrimaryLifecycleType.allCases, [.expiry, .cycle]) }
    func testLegacyStockDoesNotProduceQuantityProgress() {
        var record = LifecycleRecord(kind: .consumption)
        record.consumption.initial = Sourced(value: 100, evidence: user)
        record.consumption.measured = Sourced(value: 25, evidence: user)
        record.consumption.lastCalibration = now
        XCTAssertNil(LifecycleEngine.evaluate(record, createdAt: now, at: now).progress)
    }
    func testLegacyUsageIsRetainedWithoutLifetimePercentage() {
        var record = LifecycleRecord(kind: .usage)
        record.usage.accumulated = Sourced(value: 100, evidence: user)
        record.usage.baselineKnown = true
        record.usage.referenceLimit = Sourced(value: 200, evidence: user)
        XCTAssertNil(LifecycleEngine.evaluate(record, createdAt: now, at: now).progress)
        XCTAssertEqual(record.usage.accumulated?.value, 100)
    }
    func testMVPNewItemsRejectRetiredTypesAndCounters() throws {
        for kind in [LifeBarType.consumption, .usage] {
            XCTAssertThrowsError(try MVPScope.validateNewItem(TrackedItem(name: "Old type", lifeBarType: kind)))
        }
        let item = TrackedItem(name: "Milk", lifeBarType: .expiry)
        var record = try item.lifecycleRecord(); record.consumption.initial = Sourced(value: 1, evidence: user)
        try item.setLifecycleRecord(record)
        XCTAssertThrowsError(try MVPScope.validateNewItem(item))
    }
    func testInputRejectsCalibrationUsageAndPartialUse() throws {
        let item = ItemSnapshot(TrackedItem(name: "Milk"))
        for action in [InputAction.calibrate, .usage, .partialConsume] {
            let proposal = InputProposal(requestID: UUID(), method: .voice, intents: [StructuredIntent(action: action, targetIDs: [item.id], amount: 2)])
            XCTAssertThrowsError(try InputValidator.commands(proposal, inventory: [item]))
        }
    }
    func testExplicitInventoryFixtureIsOneBatchWithNoQuantityRequirements() throws {
        let container = SharedModelContainer.inMemory()
        let items = try seededInventory(container)
        XCTAssertEqual(items.count, 4)
        XCTAssertTrue(items.contains { $0.name == "two tomatoes" })
        for item in items {
            let record = try item.makeItem().lifecycleRecord()
            XCTAssertNil(record.consumption.initial)
            XCTAssertTrue(record.dates.isEmpty)
        }
        XCTAssertEqual(try ModelContext(container).fetchCount(FetchDescriptor<OperationLog>()), 1)
        XCTAssertTrue(try ItemOperations(container: container).undo())
        XCTAssertTrue(try read(container).isEmpty)
    }
    func testExampleMixedCompletionOpeningYesterdayAndCycleReset() throws {
        let container = SharedModelContainer.inMemory(), writer = ItemOperations(container: container)
        var inventory = try seededInventory(container)
        let filter = TrackedItem(name: "water filter", lifeBarType: .cycle, createdAt: now)
        try writer.execute(.add(ItemSnapshot(filter)), at: now)
        inventory = try read(container)
        let at = now.addingDays(20)
        let proposal = try LocalCommandParser.proposal(text: "The milk is finished, I opened the face cream yesterday, and I replaced the water filter.", inventory: inventory, requestID: UUID(), at: at)
        try writer.executeBatch(InputValidator.commands(proposal, inventory: inventory, at: at), at: at)
        let updated = try read(container)
        XCTAssertEqual(updated.first(where: { $0.name == "milk" })?.statusRaw, "consumed")
        let cream = try XCTUnwrap(updated.first { $0.name.contains("face cream") }).makeItem()
        let yesterday = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -1, to: Calendar.current.startOfDay(for: at)))
        XCTAssertEqual(try cream.lifecycleRecord().openedAt?.value, yesterday)
        let routine = try XCTUnwrap(updated.first { $0.id == filter.id }).makeItem()
        XCTAssertEqual(try routine.lifecycleRecord().recurrence.lastCompleted?.value, at)
        XCTAssertTrue(try writer.undo())
        XCTAssertEqual(Set(try read(container).map(\.id)), Set(inventory.map(\.id)))
    }
    func testReturnAfterTwoWeeksDoesNotInventMissingHistoryOrUtilization() throws {
        let container = SharedModelContainer.inMemory(), writer = ItemOperations(container: container)
        let items = try seededInventory(container), before = try XCTUnwrap(items.first { $0.name.contains("cream") })
        let plan = try LocalCommandParser.proposal(text: "I haven't updated anything for two weeks. The old groceries are gone, but the skincare products are still there.", inventory: items, requestID: UUID(), at: now.addingDays(14))
        XCTAssertThrowsError(try InputValidator.commands(plan, inventory: items))
        try writer.executeBatch(InputValidator.commands(plan, inventory: items, confirmed: true, at: now.addingDays(14)), at: now.addingDays(14))
        let after = try read(container)
        for item in after where item.categoryRaw == "food" {
            let record = try item.makeItem().lifecycleRecord()
            XCTAssertNil(record.completion?.happenedAt)
            XCTAssertEqual(record.completion?.outcome, .noLongerPresent)
        }
        let cream = try XCTUnwrap(after.first { $0.id == before.id }).makeItem()
        XCTAssertEqual(cream.status, .active)
        XCTAssertEqual(try cream.lifecycleRecord().dates, try before.makeItem().lifecycleRecord().dates)
        XCTAssertNotNil(try cream.lifecycleRecord().lastSeenAt)
        XCTAssertTrue(try writer.undo())
        XCTAssertEqual(try read(container).first(where: { $0.id == before.id }), before)
    }
    func testDuplicateReferencesCannotSilentlyCompleteBothBatches() throws {
        let a = ItemSnapshot(TrackedItem(name: "Milk")), b = ItemSnapshot(TrackedItem(name: "Milk"))
        let plan = try LocalCommandParser.proposal(text: "The milk is finished", inventory: [a, b], requestID: UUID(), at: now)
        XCTAssertTrue(plan.intents[0].requiresConfirmation)
        XCTAssertThrowsError(try InputValidator.commands(plan, inventory: [a, b], at: now))
    }
    func testUnsupportedClauseCannotPartiallyCreatePurchases() throws {
        XCTAssertThrowsError(try LocalCommandParser.proposal(text: "The milk is finished, teleport everything", inventory: [], requestID: UUID(), at: now))
    }
    func testOpeningCorrectionPreservesPrintedDate() throws {
        let container = SharedModelContainer.inMemory(), item = TrackedItem(name: "Cream", lifeBarType: .expiry, createdAt: now)
        var record = try item.lifecycleRecord()
        record.dates = [LifecycleDate(label: .expiration, timestamp: now.addingDays(100), evidence: user)]
        record.afterOpeningDays = Sourced(value: 30, evidence: user)
        try item.setLifecycleRecord(record)
        let writer = ItemOperations(container: container)
        try writer.execute(.add(ItemSnapshot(item)), at: now)
        try writer.execute(.openOn(item.id, now.addingDays(1)), at: now.addingDays(2))
        try writer.execute(.openOn(item.id, now), at: now.addingDays(3))
        let changed = try XCTUnwrap(read(container).first).makeItem()
        XCTAssertEqual(try changed.lifecycleRecord().dates, record.dates)
        XCTAssertEqual(try changed.assessment(at: now.addingDays(5)).deadlineRange?.earliest, now.addingDays(30))
    }
    func testUnknownDatesRemainUnknownWithoutDailyWork() throws {
        let item = TrackedItem(name: "Something to remember")
        for days in [0, 14, 300] { XCTAssertNil(try item.assessment(at: now.addingDays(days)).progress) }
    }
    func testManualNameEditPreservesManufacturerAndEstimatedEvidence() throws {
        let item = TrackedItem(name: "Original", lifeBarType: .expiry, createdAt: now)
        var record = try item.lifecycleRecord()
        record.dates = [LifecycleDate(label: .useBy, timestamp: now.addingDays(10), evidence: user)]
        record.estimatedDateRange = Sourced(value: DateRange(earliest: now.addingDays(5), latest: now.addingDays(8)),
            evidence: Evidence(source: .officialGuidance, verification: .estimated, reference: "dataset:example"))
        try item.setLifecycleRecord(record)
        var draft = try ManualItemDraft(item: ItemSnapshot(item), now: now)
        draft.name = "Corrected"
        let changed = try draft.snapshot(at: now).makeItem().lifecycleRecord()
        XCTAssertEqual(changed.dates, record.dates)
        XCTAssertEqual(changed.estimatedDateRange, record.estimatedDateRange)
    }
    func testManualDateOnlyReminderDoesNotBecomeManufacturerExpiry() throws {
        var draft = try ManualItemDraft(now: now)
        draft.name = "Filter"; draft.type = .cycle; draft.timing = .userDate; draft.date = now.addingDays(10)
        let item = try draft.snapshot(at: now).makeItem(), record = try item.lifecycleRecord()
        XCTAssertTrue(record.dates.isEmpty)
        XCTAssertEqual(record.recurrence.reminder?.evidence.source, .user)
        XCTAssertEqual(try item.assessment(at: now).dateMeaning, "Your reminder")
    }
    func testHistoryTimingIsOptInAndNeverStockProgress() {
        let dates = [0, 32, 67, 100].map { now.addingDays($0) }
        var record = LifecycleRecord(kind: .cycle)
        record.recurrence.completionDates = dates
        XCTAssertNil(LifecycleEngine.evaluate(record, createdAt: now, at: now.addingDays(110)).deadlineRange)
        record.recurrence.useCompletionHistory = true
        let result = LifecycleEngine.evaluate(record, createdAt: now, at: now.addingDays(110))
        XCTAssertNotNil(result.deadlineRange)
        XCTAssertEqual(result.verification, .estimated)
        XCTAssertEqual(result.dateMeaning, "Estimated replenishment window")
        XCTAssertNotNil(result.progress) // Time interval only, never measured stock.
    }
    func testSingleTapCompletionAndUndoWorkWithoutAI() throws {
        let container = SharedModelContainer.inMemory(), service = MVPItemService(container: container)
        let item = ItemSnapshot(TrackedItem(name: "Milk", createdAt: now))
        try service.add(item, at: now)
        try service.complete(item.id, happenedAt: now, at: now)
        XCTAssertEqual(try read(container).first?.statusRaw, "consumed")
        XCTAssertTrue(try service.undo())
        XCTAssertEqual(try read(container), [item])
    }
    func testMVPUpdateCannotIntroduceCountersButPreservesOldData() throws {
        let container = SharedModelContainer.inMemory(), writer = ItemOperations(container: container)
        let old = TrackedItem(name: "Old stock", lifeBarType: .consumption, createdAt: now)
        var record = try old.lifecycleRecord(); record.consumption.initial = Sourced(value: 100, evidence: user)
        try old.setLifecycleRecord(record)
        try writer.execute(.add(ItemSnapshot(old)), at: now)
        var draft = try ManualItemDraft(item: ItemSnapshot(old), now: now); draft.name = "Corrected name"
        try MVPItemService(container: container).update(draft.snapshot(at: now), at: now)
        let restored = try XCTUnwrap(read(container).first).makeItem().lifecycleRecord()
        XCTAssertEqual(restored.consumption, record.consumption)
    }
    func testOldV2JSONWithoutNewOptionalFieldsStillDecodes() throws {
        let item = TrackedItem(name: "Old item")
        let data = try XCTUnwrap(item.lifecycleData)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["completion", "lastSeenAt", "afterOpeningDays"] { object.removeValue(forKey: key) }
        item.lifecycleData = try JSONSerialization.data(withJSONObject: object)
        XCTAssertNil(try item.lifecycleRecord().completion)
        XCTAssertNil(try item.lifecycleRecord().lastSeenAt)
    }
    func testEstimatedWindowIsTimeRangeNotPreciseRemainingStock() {
        var record = LifecycleRecord(kind: .expiry)
        record.estimatedDateRange = Sourced(value: DateRange(earliest: now.addingDays(7), latest: now.addingDays(12)), evidence: Evidence(source: .user, verification: .estimated))
        let result = LifecycleEngine.evaluate(record, createdAt: now, at: now.addingDays(5))
        XCTAssertLessThan(result.progress?.lower ?? 1, result.progress?.upper ?? 0)
        XCTAssertEqual(result.verification, .estimated)
    }
    func testActiveExpiryDateOnlySurvivesDSTAndReminderKeepsChosenDay() throws {
        let civil = CivilDate(year: 2026, month: 3, day: 8, timeZoneID: "America/New_York")
        let start = try XCTUnwrap(civil.start()), end = try XCTUnwrap(civil.exclusiveEnd())
        var record = LifecycleRecord(kind: .expiry)
        let date = LifecycleDate(label: .useBy, dateOnly: civil, evidence: user)
        record.dates = [date]
        XCTAssertEqual(end.timeIntervalSince(start), 23 * 3600)
        XCTAssertGreaterThan(LifecycleEngine.evaluate(record, createdAt: start, at: end.addingTimeInterval(-60)).progress?.lower ?? 0, 0)
        XCTAssertEqual(LifecycleEngine.evaluate(record, createdAt: start, at: end).progress?.lower, 0)
        record.kind = .cycle; record.recurrence.reminder = date
        XCTAssertEqual(LifecycleEngine.evaluate(record, createdAt: start.addingDays(-5), at: start).deadlineRange?.earliest, start)
    }
    func testLegacyPrintedDateStillDrivesSingleTimeBar() {
        var record = LifecycleRecord(kind: .consumption)
        record.dates = [LifecycleDate(label: .expiration, timestamp: now.addingDays(10), evidence: user)]
        record.consumption.initial = Sourced(value: 100, evidence: user)
        let result = LifecycleEngine.evaluate(record, createdAt: now, at: now.addingDays(5))
        XCTAssertEqual(record.primaryType, .expiry)
        XCTAssertEqual(result.progress?.lower, 0.5)
        XCTAssertEqual(record.consumption.initial?.value, 100)
    }
    func testReadOnlyQueryStillDoesNotOccupyUndo() throws {
        let container = SharedModelContainer.inMemory(), writer = ItemOperations(container: container)
        let item = ItemSnapshot(TrackedItem(name: "One", createdAt: now))
        try writer.execute(.add(item), at: now)
        try writer.execute(.query)
        XCTAssertTrue(try writer.undo()); XCTAssertTrue(try read(container).isEmpty)
    }
}
