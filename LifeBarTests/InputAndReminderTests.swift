import XCTest
import SwiftData
@testable import LifeBar

private struct OfflineInputProvider: IntelligentInputProvider {
    func propose(_ request: CloudInputRequest) async throws -> Data { throw URLError(.notConnectedToInternet) }
}
private struct StaticInputProvider: IntelligentInputProvider {
    var data: Data
    func propose(_ request: CloudInputRequest) async throws -> Data { data }
}
private struct SlowInputProvider: IntelligentInputProvider {
    func propose(_ request: CloudInputRequest) async throws -> Data {
        try await Task.sleep(nanoseconds: 5_000_000_000)
        return Data()
    }
}

@MainActor
final class InputAndReminderTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private var user: Evidence { Evidence(source: .user, verification: .verified, userConfirmed: true) }
    private func expiring(days: Int, name: String = "Milk") throws -> ItemSnapshot {
        let item = TrackedItem(name: name, lifeBarType: .expiry, createdAt: now.addingDays(-10))
        var record = try item.lifecycleRecord()
        record.dates = [LifecycleDate(label: .expiration, timestamp: now.addingDays(days), evidence: user)]
        try item.setLifecycleRecord(record)
        return ItemSnapshot(item)
    }
    func testAllInputMethodsUseSameNameOnlyProposal() throws {
        for method in [InputMethod.photo, .multipleObjects, .continuousDateOCR, .barcode, .receipt, .list, .voice, .naturalLanguage, .manual] {
            let intent = StructuredIntent(action: .add, item: ItemSnapshot(TrackedItem(name: "Cat food")))
            let proposal = InputProposal(requestID: UUID(), method: method, intents: [intent])
            XCTAssertEqual(try InputValidator.commands(proposal, inventory: []).count, 1)
        }
    }
    func testMultiIntentMappingUsesOneValidatedBatch() throws {
        let a = try expiring(days: 1), b = try expiring(days: 2, name: "Shampoo")
        let proposal = InputProposal(requestID: UUID(), method: .voice, intents: [
            StructuredIntent(action: .add, item: ItemSnapshot(TrackedItem(name: "Cat food"))),
            StructuredIntent(action: .consume, targetIDs: [a.id]),
            StructuredIntent(action: .open, targetIDs: [b.id]),
            StructuredIntent(action: .query)
        ])
        XCTAssertEqual(try InputValidator.commands(proposal, inventory: [a, b]).count, 4)
    }
    func testAmbiguousAndBulkDestructiveActionsRequireConfirmation() throws {
        let a = try expiring(days: 1), b = try expiring(days: 2)
        var proposal = InputProposal(requestID: UUID(), method: .voice, intents: [StructuredIntent(action: .discard, targetIDs: [a.id, b.id])])
        XCTAssertThrowsError(try InputValidator.commands(proposal, inventory: [a, b]))
        XCTAssertEqual(try InputValidator.commands(proposal, inventory: [a, b], confirmed: true).count, 2)
        proposal.intents = [StructuredIntent(action: .consume, targetIDs: [a.id], requiresConfirmation: true)]
        XCTAssertThrowsError(try InputValidator.commands(proposal, inventory: [a]))
    }
    func testUnknownOrDuplicateTargetsAreRejected() throws {
        let a = try expiring(days: 1)
        for ids in [[UUID()], [a.id, a.id], []] {
            let proposal = InputProposal(requestID: UUID(), method: .voice, intents: [StructuredIntent(action: .consume, targetIDs: ids)])
            XCTAssertThrowsError(try InputValidator.commands(proposal, inventory: [a], confirmed: true))
        }
    }
    func testMalformedAIAndInventedVerifiedPrintedDateAreRejected() throws {
        XCTAssertThrowsError(try InputValidator.decodeCloudResponse(Data("{\"intents\":true}".utf8)))
        let item = TrackedItem(name: "Milk", lifeBarType: .expiry)
        var record = try item.lifecycleRecord()
        record.dates = [LifecycleDate(label: .expiration, timestamp: now, evidence: Evidence(source: .printedProduct, verification: .verified, observedText: "12/12", userConfirmed: true))]
        try item.setLifecycleRecord(record)
        let proposal = InputProposal(requestID: UUID(), method: .photo, intents: [StructuredIntent(action: .add, item: ItemSnapshot(item))])
        XCTAssertThrowsError(try InputValidator.decodeCloudResponse(JSONEncoder().encode(proposal)))
    }
    func testCloudMetadataPatchPreservesVerifiedDates() throws {
        let original = try expiring(days: 1)
        let proposal = InputProposal(requestID: UUID(), method: .voice, intents: [
            StructuredIntent(action: .update, targetIDs: [original.id], patch: ItemMetadataPatch(name: "Renamed milk"))
        ])
        let decoded = try InputValidator.decodeCloudResponse(JSONEncoder().encode(proposal))
        let commands = try InputValidator.commands(decoded, inventory: [original])
        guard case .update(let edited) = commands[0] else { return XCTFail("Expected update") }
        XCTAssertEqual(edited.name, "Renamed milk")
        XCTAssertEqual(try edited.makeItem().lifecycleRecord().dates, try original.makeItem().lifecycleRecord().dates)
    }
    func testCloudCannotForgeVerifiedQuantityOrManualAuthority() throws {
        let item = TrackedItem(name: "Food", lifeBarType: .consumption)
        var record = try item.lifecycleRecord()
        record.consumption.initial = Sourced(value: 100, evidence: user)
        try item.setLifecycleRecord(record)
        let forged = InputProposal(requestID: UUID(), method: .voice, intents: [StructuredIntent(action: .add, item: ItemSnapshot(item))])
        XCTAssertThrowsError(try InputValidator.decodeCloudResponse(JSONEncoder().encode(forged)))
        let manual = InputProposal(requestID: UUID(), method: .manual, intents: [StructuredIntent(action: .query)])
        XCTAssertThrowsError(try InputValidator.decodeCloudResponse(JSONEncoder().encode(manual)))
    }
    func testReplenishmentCanTargetACompletedItem() throws {
        let container = SharedModelContainer.inMemory(), writer = ItemOperations(container: container)
        let item = TrackedItem(name: "Cat food", lifeBarType: .consumption, createdAt: now)
        try writer.execute(.add(ItemSnapshot(item)), at: now)
        let inventory = try writer.execute(.consume(item.id), at: now.addingDays(30))
        let proposal = InputProposal(requestID: UUID(), method: .voice, intents: [StructuredIntent(action: .replenish, targetIDs: [item.id])])
        let commands = try InputValidator.commands(proposal, inventory: inventory)
        let result = try writer.executeBatch(commands, at: now.addingDays(31))
        XCTAssertEqual(result.first?.statusRaw, "active")
        XCTAssertEqual(result.first?.id, item.id)
    }
    func testCloudAttemptBudgetAlsoCountsFailedProviders() async {
        let coordinator = InputCoordinator(policy: CloudInputPolicy(maxRequestsPerSession: 1))
        do {
            _ = try await coordinator.propose(CloudInputRequest(id: UUID(), text: "Milk", containsSensitiveInformation: false, explicitConsent: false),
                providers: [OfflineInputProvider(), StaticInputProvider(data: Data())])
            XCTFail("Expected request budget limit")
        } catch { XCTAssertEqual(error as? InputCoordinator.Failure, .budgetExceeded) }
    }
    func testLocallyDetectedDuplicateBatchesRequireClarificationEvenIfAIDoesNotFlagThem() throws {
        let a = try expiring(days: 1), b = try expiring(days: 5)
        let proposal = InputProposal(requestID: UUID(), method: .voice, intents: [StructuredIntent(action: .consume, targetIDs: [a.id])])
        XCTAssertThrowsError(try InputValidator.commands(proposal, inventory: [a, b]))
        XCTAssertEqual(try InputValidator.commands(proposal, inventory: [a, b], confirmed: true).count, 1)
    }
    func testCloudCannotInventHistoricalConsumptionOrMeasuredUsageBaseline() throws {
        let item = TrackedItem(name: "Cat food", lifeBarType: .consumption)
        var record = try item.lifecycleRecord()
        record.consumption.completedPeriods = [32, 35, 33].map { ConsumptionPeriod(durationDays: Double($0), initialQuantity: nil, unit: nil) }
        try item.setLifecycleRecord(record)
        let proposal = InputProposal(requestID: UUID(), method: .photo, intents: [StructuredIntent(action: .add, item: ItemSnapshot(item))])
        XCTAssertThrowsError(try InputValidator.decodeCloudResponse(JSONEncoder().encode(proposal)))
    }
    func testContinuousDateObservationNeedsProductAssociation() {
        let productID = UUID()
        let observation = DateObservation(productID: productID, labelText: "03/04/2026", date: nil, ocrQuality: 0.99, possibleProductIDs: [productID])
        XCTAssertTrue(observation.needsConfirmation)
    }
    func testOfflineInputPreservesDraftAndTranscript() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { do { try FileManager.default.removeItem(at: directory) } catch { XCTFail("Cleanup: \(error)") } }
        let drafts = InputDraftStore(directory: directory)
        let service = InputApplicationService(drafts: drafts, coordinator: InputCoordinator(), container: SharedModelContainer.inMemory())
        let draft = InputDraft(id: UUID(), method: .voice, text: "I bought cat food", updatedAt: now)
        let request = CloudInputRequest(id: draft.id, text: draft.text, containsSensitiveInformation: false, explicitConsent: false)
        do { _ = try await service.propose(draft: draft, request: request, providers: [OfflineInputProvider()]); XCTFail("Expected offline") }
        catch { XCTAssertEqual((error as? URLError)?.code, .notConnectedToInternet) }
        let recovered = try await InputDraftStore(directory: directory).recover()
        XCTAssertEqual(recovered, [draft])
    }
    func testDraftIsRemovedAfterAtomicApplyAndReceiptPreventsReplay() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { do { try FileManager.default.removeItem(at: directory) } catch { XCTFail("Cleanup: \(error)") } }
        let store = InputDraftStore(directory: directory), id = UUID(), container = SharedModelContainer.inMemory()
        try await store.save(InputDraft(id: id, method: .manual, text: "Milk", updatedAt: now))
        let service = InputApplicationService(drafts: store, coordinator: InputCoordinator(), container: container)
        let proposal = InputProposal(requestID: id, method: .manual, intents: [StructuredIntent(action: .add, item: ItemSnapshot(TrackedItem(name: "Milk", createdAt: now)))])
        let applied = try await service.apply(proposal, at: now)
        XCTAssertEqual(applied, .applied(draftCleanupPending: false))
        let recovered = try await store.recover()
        XCTAssertTrue(recovered.isEmpty)
        let repeated = try await service.apply(proposal, at: now)
        XCTAssertEqual(repeated, .alreadyApplied)
        XCTAssertEqual(try ModelContext(container).fetchCount(FetchDescriptor<TrackedItem>()), 1)
    }
    func testCloudPolicyBlocksSensitiveTransmissionWithoutConsent() async {
        let coordinator = InputCoordinator()
        do {
            _ = try await coordinator.propose(CloudInputRequest(id: UUID(), text: "Passport", containsSensitiveInformation: true, explicitConsent: false), providers: [StaticInputProvider(data: Data())])
            XCTFail("Consent required")
        } catch { XCTAssertEqual(error as? InputCoordinator.Failure, .sensitiveConsentRequired) }
    }
    func testProviderFallbackOnInvalidResponseAndDuplicatePrevention() async throws {
        let proposal = InputProposal(requestID: UUID(), method: .voice, intents: [StructuredIntent(action: .query)])
        let data = try JSONEncoder().encode(proposal), coordinator = InputCoordinator()
        let request = CloudInputRequest(id: proposal.requestID, text: "What is saved?", containsSensitiveInformation: false, explicitConsent: false)
        let response = try await coordinator.propose(request, providers: [StaticInputProvider(data: Data("invalid".utf8)), StaticInputProvider(data: data)])
        XCTAssertEqual(response, data)
        do { _ = try await coordinator.propose(request, providers: [StaticInputProvider(data: data)]); XCTFail("Duplicate") }
        catch { XCTAssertEqual(error as? InputCoordinator.Failure, .duplicateRequest) }
    }
    func testCooperativeProviderTimeout() async {
        let coordinator = InputCoordinator(policy: CloudInputPolicy(timeoutSeconds: 0.01, maxAttempts: 1))
        do {
            _ = try await coordinator.propose(CloudInputRequest(id: UUID(), text: "Milk", containsSensitiveInformation: false, explicitConsent: false), providers: [SlowInputProvider()])
            XCTFail("Expected timeout")
        } catch { XCTAssertEqual(error as? InputCoordinator.Failure, .timeout) }
    }
    func testDisabledOrUnknownInventoryDoesNotNotify() throws {
        let unknown = ItemSnapshot(TrackedItem(name: "Unknown"))
        XCTAssertNil(try ReminderPolicy.plan(items: [unknown], preferences: ReminderPreferences(enabled: true), now: now))
        XCTAssertNil(try ReminderPolicy.plan(items: [expiring(days: 1)], preferences: ReminderPreferences(), now: now))
    }
    func testDigestLeadTimeCopyAndScheduledHourMinute() throws {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let preferences = ReminderPreferences(enabled: true, leadDays: 2, hour: 9, minute: 30)
        let plan = try XCTUnwrap(ReminderPolicy.plan(items: [expiring(days: 1), expiring(days: 2, name: "Filter"), expiring(days: 10, name: "Later")], preferences: preferences, now: now, calendar: calendar))
        XCTAssertEqual(plan.candidates.count, 2)
        XCTAssertTrue(plan.body.contains("Milk")); XCTAssertTrue(plan.body.contains("Filter"))
        XCTAssertEqual(calendar.component(.hour, from: plan.scheduledAt), 9)
        XCTAssertEqual(calendar.component(.minute, from: plan.scheduledAt), 30)
    }
    func testReminderDeduplicationSnoozeAndQuietHours() throws {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let item = try expiring(days: 1), preferences = ReminderPreferences(enabled: true, hour: 23)
        let plan = try XCTUnwrap(ReminderPolicy.plan(items: [item], preferences: preferences, now: now, calendar: calendar))
        XCTAssertEqual(calendar.component(.hour, from: plan.scheduledAt), 8)
        XCTAssertNil(try ReminderPolicy.plan(items: [item], preferences: preferences, now: now, deliveredKeys: Set(plan.candidates.map(\.deduplicationKey))))
        XCTAssertNil(try ReminderPolicy.plan(items: [item], preferences: preferences, now: now, snoozedUntil: [item.id: now.addingDays(20)]))
    }
    func testFourThemesPersistWithoutChangingInventory() throws {
        let suite = "ThemeTests-\(UUID())", defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("minimalist", forKey: DefaultsKey.selectedTheme)
        let manager = ThemeManager(defaults: defaults)
        XCTAssertEqual(manager.selected, .minimal)
        for theme in LifeBarTheme.allCases {
            manager.selected = theme
            XCTAssertEqual(ThemeManager(defaults: defaults).selected, theme)
        }
        XCTAssertEqual(LifeBarTheme.allCases.count, 4)
    }
    func testMonetizationDoesNotEnforcePreliminaryLimits() async throws {
        let entitlement = try await UnrestrictedDevelopmentEntitlement().entitlement()
        XCTAssertNil(entitlement.activeItemLimit)
        XCTAssertNil(entitlement.cloudRequestLimit)
        XCTAssertNil(AIScanQuota.remaining())
    }
}
