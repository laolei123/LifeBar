import XCTest
import SwiftData
@testable import LifeBar

private actor TestDigestScheduler: DigestScheduling {
    var status: DigestPermission
    private(set) var plans: [DigestPlan] = []
    private(set) var permissionRequests = 0
    init(status: DigestPermission = .allowed) { self.status = status }
    func permission() async -> DigestPermission { status }
    func requestPermission() async throws -> Bool { permissionRequests += 1; status = .allowed; return true }
    func replace(_ plans: [DigestPlan]) async throws { self.plans = plans }
}
@MainActor
final class Phase4Tests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_767_254_400) // Jan 1, 2026 08:00 UTC
    private func calendar() throws -> Calendar {
        var value = Calendar(identifier: .gregorian); value.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0)); return value
    }
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: url) }
        return url
    }
    private func defaults() throws -> UserDefaults {
        let suite = "Phase4Tests-\(UUID().uuidString)"
        let value = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        return value
    }
    private func item(_ name: String = "Milk", end: Date? = nil, category: ItemCategory = .food, sample: Bool = false) -> ItemSnapshot {
        ItemSnapshot(TrackedItem(name: name, category: category, icon: "food", createdAt: now.addingDays(-5),
            expiryDate: end ?? now.addingDays(1), cycleDays: 6, isSample: sample))
    }
    func testSnapshotRoundTripIncludesCountsThemeAndProjection() throws {
        let bridge = WidgetSnapshotStore(directory: try folder())
        let milk = item()
        let snapshot = WidgetSnapshot(items: [WidgetItem(milk, at: now)], theme: .pixel, at: now)
        try bridge.write(snapshot)
        XCTAssertEqual(try bridge.read(), snapshot)
        XCTAssertEqual(snapshot.totalActiveCount, 1)
        XCTAssertEqual(snapshot.urgentCount, 1)
        XCTAssertEqual(snapshot.items.first?.storageLocation, "Fridge")
        XCTAssertEqual(snapshot.items.first?.lifecycle, .expiry)
        XCTAssertEqual(snapshot.items.first?.remainingHP, milk.progress(at: now))
    }
    func testUrgencySortingExcludesPausedAndRecomputesWithoutAppLaunch() {
        let expired = WidgetItem(item("Expired", end: now.addingDays(-1)), at: now)
        let soon = WidgetItem(item("Soon"), at: now)
        let later = WidgetItem(item("Later", end: now.addingDays(5)), at: now)
        var pausedItem = item("Paused"); pausedItem.isFrozen = true; pausedItem.frozenAt = now.addingDays(-1)
        let snapshot = WidgetSnapshot(items: [later, soon, WidgetItem(pausedItem, at: now), expired], theme: .minimalist, at: now)
        XCTAssertEqual(snapshot.urgentItems(at: now).map(\.name), ["Expired", "Soon"])
        XCTAssertTrue(snapshot.urgentItems(at: now.addingDays(4)).contains { $0.name == "Later" })
        XCTAssertFalse(snapshot.urgentItems(at: now.addingDays(4)).contains { $0.name == "Paused" })
    }
    func testThemeSyncChangesOnlyPresentationAndReloadHookFires() throws {
        let bridge = WidgetSnapshotStore(directory: try folder())
        let preferences = try defaults()
        let model = InventoryViewModel(defaults: preferences)
        var reloads = 0
        model.connect(to: SharedModelContainer.inMemory(), seed: false, bridge: bridge) { reloads += 1 }
        XCTAssertTrue(model.perform(.add(item(end: .now.addingDays(1))), message: "Added"))
        let before = try XCTUnwrap(bridge.read())
        let theme = ThemeManager(defaults: preferences)
        theme.onThemeChange = { model.updateWidgetTheme($0.widgetTheme) }
        theme.theme = .pixel
        let after = try XCTUnwrap(bridge.read())
        XCTAssertEqual(after.theme, .pixel)
        XCTAssertEqual(before.items, after.items)
        model.reload()
        XCTAssertEqual(try bridge.read()?.theme, .pixel)
        XCTAssertGreaterThan(reloads, 1)
    }
    func testDuplicateWidgetTapsCoalesceAndSeparateItemsKeepTheirFiles() throws {
        let bridge = WidgetSnapshotStore(directory: try folder())
        let first = WidgetItem(item(), at: now); let second = WidgetItem(item("Eggs"), at: now)
        try bridge.write(WidgetSnapshot(items: [first, second], theme: .minimalist, at: now))
        let a = try bridge.enqueue(kind: .consume, itemID: first.id, at: now)
        let b = try bridge.enqueue(kind: .consume, itemID: first.id, at: now)
        try bridge.enqueue(kind: .consume, itemID: second.id, at: now)
        XCTAssertEqual(a.id, b.id)
        XCTAssertEqual(try bridge.pending().count, 2)
        try bridge.acknowledge(a)
        XCTAssertEqual(try bridge.pending().first?.itemID, second.id)
    }
    func testWidgetConsumeReconcilesWithUndoAndAcknowledgement() throws {
        let bridge = WidgetSnapshotStore(directory: try folder()); let container = SharedModelContainer.inMemory()
        let model = InventoryViewModel(defaults: try defaults())
        model.connect(to: container, seed: false, bridge: bridge)
        let milk = item(end: .now.addingDays(1))
        XCTAssertTrue(model.perform(.add(milk), message: "Added"))
        let action = try bridge.enqueue(kind: .consume, itemID: milk.id)
        model.foreground()
        XCTAssertEqual(model.items.first?.status, .consumed)
        XCTAssertTrue(try bridge.pending().isEmpty)
        XCTAssertTrue(model.hasAIRequest(action.id))
        model.undo()
        XCTAssertEqual(model.items.first?.status, .active)
        let next = try bridge.enqueue(kind: .consume, itemID: milk.id)
        XCTAssertNotEqual(action.id, next.id, "An explicit new tap after Undo uses the new snapshot revision")
    }
    func testWidgetResetUsesAtomicEngineAndUndoRestoresCycleDates() throws {
        let bridge = WidgetSnapshotStore(directory: try folder()); let model = InventoryViewModel(defaults: try defaults())
        model.connect(to: SharedModelContainer.inMemory(), seed: false, bridge: bridge)
        let filter = item("Filter", end: .now.addingDays(-1), category: .gear)
        XCTAssertTrue(model.perform(.add(filter), message: "Added"))
        try bridge.enqueue(kind: .reset, itemID: filter.id)
        model.reconcileWidgetActions()
        XCTAssertGreaterThan(try XCTUnwrap(model.items.first?.expiryDate), filter.expiryDate)
        model.undo()
        XCTAssertEqual(model.items.first?.expiryDate, filter.expiryDate)
    }
    func testStaleQueuedActionDoesNotOverwriteEditedBatch() throws {
        let bridge = WidgetSnapshotStore(directory: try folder()); let model = InventoryViewModel(defaults: try defaults())
        model.connect(to: SharedModelContainer.inMemory(), seed: false, bridge: bridge)
        var milk = item(end: .now.addingDays(1))
        XCTAssertTrue(model.perform(.add(milk), message: "Added"))
        try bridge.enqueue(kind: .consume, itemID: milk.id)
        milk.quantity = 2
        XCTAssertTrue(model.perform(.update(milk), message: "Edited"))
        model.reconcileWidgetActions()
        XCTAssertEqual(model.items.first?.status, .active)
        XCTAssertEqual(model.items.first?.quantity, 2)
        XCTAssertTrue(try bridge.pending().isEmpty)
        XCTAssertNotNil(model.errorMessage)
    }
    func testReplayAfterDatabaseSaveBeforeAcknowledgementDoesNotApplyTwice() throws {
        let bridge = WidgetSnapshotStore(directory: try folder()); let container = SharedModelContainer.inMemory()
        let model = InventoryViewModel(defaults: try defaults()); model.connect(to: container, seed: false, bridge: bridge)
        let milk = item(end: .now.addingDays(1)); XCTAssertTrue(model.perform(.add(milk), message: "Added"))
        let action = try bridge.enqueue(kind: .consume, itemID: milk.id)
        try ItemOperations(container: container).execute(.consume(milk.id), requestID: action.id)
        model.foreground()
        let logs = try ModelContext(container).fetch(FetchDescriptor<OperationLog>())
        XCTAssertEqual(logs.filter { $0.requestID == action.id }.count, 1)
        XCTAssertTrue(try bridge.pending().isEmpty)
    }
    func testFallbackDisablesActionsAndMissingSnapshotIsSafe() throws {
        let bridge = WidgetSnapshotStore(directory: try folder(), isShared: false)
        XCTAssertNil(try bridge.read())
        XCTAssertThrowsError(try bridge.enqueue(kind: .consume, itemID: UUID()))
    }
    func testDeepLinksValidateRoutesWithoutMutationCommands() throws {
        let id = UUID()
        XCTAssertEqual(LifeBarRoute(url: try XCTUnwrap(LifeBarRoute.today.url)), .today)
        XCTAssertEqual(LifeBarRoute(url: try XCTUnwrap(LifeBarRoute.item(id).url)), .item(id))
        XCTAssertNil(LifeBarRoute(url: try XCTUnwrap(URL(string: "lifebar://item/not-a-uuid"))))
        XCTAssertNil(LifeBarRoute(url: try XCTUnwrap(URL(string: "https://today"))))
        XCTAssertNil(LifeBarRoute(url: try XCTUnwrap(URL(string: "lifebar://consume/\(id)"))))
    }
    func testDigestHasNoPlansForHealthyPausedOrSampleItems() throws {
        var paused = item(end: now.addingDays(-1)); paused.isFrozen = true; paused.frozenAt = now.addingDays(-2)
        let items = [item(end: now.addingDays(40)), paused, item(sample: true)].map { WidgetItem($0, at: now) }
        XCTAssertTrue(DigestPlanner.plans(items: items, preferences: .init(enabled: true), now: now, calendar: try calendar()).isEmpty)
    }
    func testDigestSingularAndPluralCopy() throws {
        let items = [WidgetItem(item(), at: now), WidgetItem(item("Spinach", end: now.addingTimeInterval(3600)), at: now)]
        let single = try XCTUnwrap(DigestPlanner.plans(items: [items[0]], preferences: .init(enabled: true), now: now, calendar: calendar()).first)
        XCTAssertTrue(single.body.hasPrefix("1 item needs attention today:"))
        let multiple = try XCTUnwrap(DigestPlanner.plans(items: items, preferences: .init(enabled: true), now: now, calendar: calendar()).first)
        XCTAssertTrue(multiple.body.hasPrefix("2 items need attention today:"))
        XCTAssertTrue(multiple.body.contains("Spinach (today)"))
        XCTAssertEqual(multiple.urgentCount, 2)
    }
    func testLeadTimeFiltersByCalendarDayAndTriggerUsesConfiguredTime() throws {
        let calendar = try calendar()
        let deadline = now.addingDays(2).addingTimeInterval(3600 * 10)
        let items = [WidgetItem(item(end: deadline), at: now)]
        let short = DigestPlanner.plans(items: items, preferences: .init(enabled: true, hour: 9, minute: 45, leadDays: 1), now: now, calendar: calendar)
        XCTAssertFalse(short.contains { calendar.isDate($0.fireDate, inSameDayAs: now) })
        let long = DigestPlanner.plans(items: items, preferences: .init(enabled: true, hour: 9, minute: 45, leadDays: 2), now: now, calendar: calendar)
        let first = try XCTUnwrap(long.first)
        XCTAssertTrue(calendar.isDate(first.fireDate, inSameDayAs: now))
        XCTAssertEqual(calendar.component(.hour, from: first.fireDate), 9)
        XCTAssertEqual(calendar.component(.minute, from: first.fireDate), 45)
        XCTAssertEqual(first.triggerComponents.hour, 9)
        XCTAssertEqual(first.triggerComponents.minute, 45)
        XCTAssertNil(first.triggerComponents.timeZone)
        XCTAssertLessThanOrEqual(long.count, 7)
        XCTAssertEqual(Set(long.map { calendar.startOfDay(for: $0.fireDate) }).count, long.count)
    }
    func testNextMidnightHonorsDSTInsteadOfAdding24Hours() throws {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8)))
        XCTAssertEqual(LifeBarClock.nextMidnight(after: date, calendar: calendar).timeIntervalSince(date), 23 * 3600)
    }
    func testNotificationManagerPermissionOffAndDisableClearPlans() async throws {
        let scheduler = TestDigestScheduler(status: .denied)
        let manager = NotificationManager(defaults: try defaults(), scheduler: scheduler, now: { self.now })
        manager.updateInventory([WidgetItem(item(), at: now)])
        await manager.configure(.init(enabled: true)); await manager.waitUntilIdle()
        XCTAssertEqual(manager.permission, .denied)
        let requests = await scheduler.permissionRequests
        let deniedPlans = await scheduler.plans
        XCTAssertEqual(requests, 0); XCTAssertTrue(deniedPlans.isEmpty)
        await manager.configure(.init(enabled: false)); await manager.waitUntilIdle()
        let cleared = await scheduler.plans; XCTAssertTrue(cleared.isEmpty)
    }
    func testDailyQuietLedgerAvoidsSecondDigestAfterTimeChange() async throws {
        let calendar = Calendar.current
        var time = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: 8)))
        let scheduler = TestDigestScheduler()
        let manager = NotificationManager(defaults: try defaults(), scheduler: scheduler, now: { time })
        let candidate = WidgetItem(ItemSnapshot(TrackedItem(name: "Milk", category: .food, icon: "milk",
            createdAt: time.addingDays(-1), expiryDate: time.addingTimeInterval(3600 * 10), cycleDays: 2)), at: time)
        manager.updateInventory([candidate])
        await manager.configure(.init(enabled: true, hour: 9)); await manager.waitUntilIdle()
        let first = await scheduler.plans; XCTAssertTrue(first.contains { calendar.isDate($0.fireDate, inSameDayAs: time) })
        time = time.addingTimeInterval(3600 * 2)
        await manager.configure(.init(enabled: true, hour: 11)); await manager.waitUntilIdle()
        let revised = await scheduler.plans
        XCTAssertFalse(revised.contains { calendar.isDate($0.fireDate, inSameDayAs: time) })
    }
    func testIntentRejectsChangedStateFromAnOlderRenderedWidget() throws {
        let bridge = WidgetSnapshotStore(directory: try folder())
        let original = item()
        let snapshot = WidgetSnapshot(items: [WidgetItem(original, at: now)], theme: .minimalist, at: now)
        try bridge.write(snapshot)
        let displayedToken = try WidgetItem(original, at: now).stateToken()
        var edited = original; edited.quantity = 2
        try bridge.write(WidgetSnapshot(items: [WidgetItem(edited, at: now)], theme: .minimalist, at: now))
        XCTAssertThrowsError(try bridge.enqueue(kind: .consume, itemID: original.id, expectedToken: displayedToken, sourceRevision: snapshot.revision, at: now))
        XCTAssertTrue(try bridge.pending().isEmpty)
    }
    func testExplicitEnableRequestsPermissionAndEmptyInventoryCancelsDigest() async throws {
        let scheduler = TestDigestScheduler(status: .notDetermined)
        let manager = NotificationManager(defaults: try defaults(), scheduler: scheduler, now: { self.now })
        manager.updateInventory([WidgetItem(item(), at: now)])
        await manager.configure(.init(enabled: true)); await manager.waitUntilIdle()
        let requests = await scheduler.permissionRequests
        let enabled = await scheduler.plans
        XCTAssertEqual(requests, 1); XCTAssertFalse(enabled.isEmpty)
        manager.updateInventory([]); await manager.waitUntilIdle()
        let empty = await scheduler.plans; XCTAssertTrue(empty.isEmpty)
    }

}
