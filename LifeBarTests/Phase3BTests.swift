import XCTest
import SwiftData
import UIKit
@testable import LifeBar

private final class AIURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var handler: (@Sendable (URLRequest) throws -> (HTTPURLResponse, Data))?
    static func install(_ value: @escaping @Sendable (URLRequest) throws -> (HTTPURLResponse, Data)) {
        lock.lock(); defer { lock.unlock() }; handler = value
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.lock(); let current = Self.handler; Self.lock.unlock()
        do {
            guard let current else { throw URLError(.badServerResponse) }
            let (response, data) = try current(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data); client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() { }
}
private actor TestAuthorizer: RequestAuthorizing {
    private(set) var signedBody: Data?
    func headers(body: Data, path: String) async throws -> [String: String] {
        signedBody = body
        return ["X-Device-ID": "00000000-0000-4000-8000-000000000001", "X-App-Attest": "test-only-assertion"]
    }
}
private struct FailingAI: LifeBarAPI {
    func checkHealth() async throws -> HealthDTO { throw AIClientError.offline }
    func parseVision(imageData: Data, locale: String, timezone: String, localOcrHint: String?) async throws -> WorkerEnvelope<VisionResultDTO> { throw AIClientError.offline }
    func parseNaturalLanguage(text: String, inventorySummary: [InventorySummaryDTO], timezone: String) async throws -> WorkerEnvelope<NLResultDTO> { throw AIClientError.offline }
}
@MainActor
final class Phase3BTests: XCTestCase {
    private func item(_ name: String = "Milk") -> WorkerItemDTO {
        WorkerItemDTO(name: name, quantity: 1, category: .food, storageLocation: .fridge, priceUSD: nil,
            cycleDays: 7, dateSource: .none, expiryDate: nil, purchaseDate: nil, dateEvidence: nil,
            uncertainFields: [], needsReview: false)
    }
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: url) }
        return url
    }
    private func defaults() throws -> UserDefaults {
        let suite = "LifeBarAI-\(UUID().uuidString)"
        let value = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        return value
    }
    private func client(quotas: QuotaStore, authorizer: TestAuthorizer = TestAuthorizer()) throws -> LifeBarAPIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AIURLProtocol.self]
        return LifeBarAPIClient(configuration: .init(baseURL: try XCTUnwrap(URL(string: "https://worker.test")), sharedSecret: "test-secret"),
            authorizer: authorizer, quotas: quotas, session: URLSession(configuration: configuration))
    }
    func testVisionDecodesContractAndPersistsQuotaAndProvider() async throws {
        let quotaDefaults = try defaults(); let quotas = QuotaStore(defaults: quotaDefaults)
        let payload = try JSONEncoder().encode(WorkerEnvelope(data: VisionResultDTO(documentType: "packaging", items: [item()]), meta: WorkerMetadata(providerUsed: "gemini", requestId: "request")))
        AIURLProtocol.install { request in
            XCTAssertEqual(request.url?.path, "/v1/vision/parse")
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-App-Secret"), "test-secret")
            let response = try XCTUnwrap(HTTPURLResponse(url: XCTUnwrap(request.url), statusCode: 200, httpVersion: nil,
                headerFields: ["X-Quota-Remaining": "4", "X-Quota-Limit": "5", "X-Quota-Reset": "2027-01-01T00:00:00.000Z"]))
            return (response, payload)
        }
        let signer = TestAuthorizer(); let api = try client(quotas: quotas, authorizer: signer)
        let result = try await api.parseVision(imageData: Data([1, 2, 3]), locale: "en-US", timezone: "UTC", localOcrHint: "Milk")
        XCTAssertEqual(result.data.items.first?.name, "Milk")
        XCTAssertEqual(quotas.values[.vision]?.remaining, 4)
        XCTAssertEqual(QuotaStore(defaults: quotaDefaults).values[.vision]?.providerUsed, "gemini")
        let signedValue = await signer.signedBody
        let signed = try XCTUnwrap(signedValue)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: signed) as? [String: Any])
        XCTAssertEqual(body["mimeType"] as? String, "image/jpeg")
        XCTAssertEqual(body["localOcrHint"] as? String, "Milk")
    }
    func testNLDecodingMatchesAllSixOperationNames() throws {
        let json = """
        {"operations":[
          {"operation":"Add","item":{"name":"Eggs","quantity":2,"category":"food","storageLocation":"Fridge","priceUSD":null,"cycleDays":7,"dateSource":"none","expiryDate":null,"purchaseDate":null,"dateEvidence":null,"uncertainFields":[],"needsReview":false},"requiresConfirmation":false,"clarification":null},
          {"operation":"Update","targetId":null,"targetName":"Beef","changes":{"storageLocation":"Freezer","isFrozen":true},"requiresConfirmation":true,"clarification":"Which batch?"},
          {"operation":"Consume","targetId":null,"targetName":"Milk","quantity":1,"requiresConfirmation":true,"clarification":"Confirm"},
          {"operation":"Discard","targetId":null,"targetName":"Milk","quantity":null,"requiresConfirmation":true,"clarification":"Confirm"},
          {"operation":"Reset","targetId":null,"targetName":"Filter","quantity":null,"requiresConfirmation":true,"clarification":"Confirm"},
          {"operation":"Query","query":"What is due?","requiresConfirmation":false,"clarification":null}
        ],"requiresConfirmation":true,"clarification":"Review plan"}
        """
        let result = try JSONDecoder().decode(NLResultDTO.self, from: Data(json.utf8))
        XCTAssertEqual(result.operations.map(\.operation), [.Add, .Update, .Consume, .Discard, .Reset, .Query])
        XCTAssertEqual(result.operations[1].changes?.storageLocation, .freezer)
    }
    func testHTTP429RecordsQuotaWithoutLosingErrorCode() async throws {
        let quotas = QuotaStore(defaults: try defaults()); let api = try client(quotas: quotas)
        AIURLProtocol.install { request in
            let response = try XCTUnwrap(HTTPURLResponse(url: XCTUnwrap(request.url), statusCode: 429, httpVersion: nil,
                headerFields: ["X-Quota-Remaining": "0", "X-Quota-Limit": "10", "X-Quota-Reset": "2027-01-01T00:00:00Z", "Retry-After": "60"]))
            return (response, Data("{\"error\":{\"code\":\"QUOTA_EXCEEDED\",\"message\":\"Monthly quota exceeded\",\"requestId\":\"test\"}}".utf8))
        }
        do { _ = try await api.parseNaturalLanguage(text: "milk", inventorySummary: [], timezone: "UTC"); XCTFail("Expected 429") }
        catch let error as AIClientError { XCTAssertEqual(error, .http(429, "QUOTA_EXCEEDED", "Monthly quota exceeded", 60)) }
        XCTAssertEqual(quotas.values[.nl]?.remaining, 0)
    }
    func testOfflineAndTimeoutErrorsAreTyped() async throws {
        let api = try client(quotas: QuotaStore(defaults: try defaults()))
        for (code, expected) in [(URLError.Code.notConnectedToInternet, AIClientError.offline), (.timedOut, .timedOut)] {
            AIURLProtocol.install { _ in throw URLError(code) }
            do { _ = try await api.checkHealth(); XCTFail("Expected failure") }
            catch let error as AIClientError { XCTAssertEqual(error, expected) }
        }
    }
    func testQuotaRejectsInvalidAndUnverifiedZeroHeaders() throws {
        let url = try XCTUnwrap(URL(string: "https://worker.test"))
        for headers in [["X-Quota-Limit": "0", "X-Quota-Remaining": "0"], ["X-Quota-Limit": "5", "X-Quota-Remaining": "6", "X-Quota-Reset": "bad"]] {
            let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: headers))
            XCTAssertNil(QuotaSnapshot.parse(response))
        }
    }
    func testVoiceDraftSurvivesNetworkFailureAndRecovery() async throws {
        let directory = try folder(); let drafts = DraftStore(directory: directory)
        let voice = VoiceCommandModel(store: drafts)
        let inventory = InventoryViewModel(defaults: try defaults()); inventory.connect(to: SharedModelContainer.inMemory(), seed: false)
        await voice.connect(client: FailingAI()); voice.edit("Finished one milk")
        await voice.parse(inventory: inventory)
        let restored = try await DraftStore(directory: directory).voice()
        XCTAssertEqual(restored.text, "Finished one milk")
        XCTAssertTrue(restored.operations.isEmpty)
        XCTAssertNotNil(voice.message)
    }
    func testInterruptedCaptureAndOutOfOrderVoiceWritesRecover() async throws {
        let directory = try folder(); let drafts = DraftStore(directory: directory)
        var capture = CaptureDraft(); capture.imageData = Data([1, 2, 3]); capture.status = .processing
        try await drafts.save(capture)
        let correction = CorrectionMemoryStore(url: directory.appendingPathComponent("corrections.data"))
        let model = CaptureSessionModel(store: drafts, corrections: correction)
        await model.connect(client: FailingAI())
        XCTAssertEqual(model.drafts.first?.status, .failed)
        XCTAssertEqual(model.drafts.first?.imageData, capture.imageData)
        var latest = VoiceDraft(); latest.text = "new"; latest.revision = 2
        var old = VoiceDraft(); old.text = "old"; old.revision = 1
        try await drafts.saveVoice(latest); try await drafts.saveVoice(old)
        let recovered = try await drafts.voice(); XCTAssertEqual(recovered.text, "new")
    }
    func testCorrectionMemoryPersistsAndOnlyChangesCorrectedFields() async throws {
        let url = try folder().appendingPathComponent("corrections.data")
        let store = CorrectionMemoryStore(url: url)
        var corrected = item("Oat Milk"); corrected.category = .gear; corrected.storageLocation = .pantry
        try await store.remember(original: "  MILK ", corrected: corrected)
        let applied = try await CorrectionMemoryStore(url: url).apply(to: item("milk"))
        XCTAssertEqual(applied.name, "Oat Milk"); XCTAssertEqual(applied.category, .gear); XCTAssertEqual(applied.storageLocation, .pantry)
        XCTAssertEqual(applied.dateSource, .none); XCTAssertNil(applied.expiryDate); XCTAssertTrue(applied.needsReview)
    }
    func testPartialConsumptionAndDiscardAreAtomicAndUndoable() throws {
        let container = SharedModelContainer.inMemory(); let service = ItemOperations(container: container)
        var original = ItemSnapshot(TrackedItem(name: "Milk", category: .food, icon: "milk", lifespanDays: 7))
        original.quantity = 3; original.estimatedPrice = 12
        try service.execute(.add(original))
        let result = try service.execute(.consume(original.id, quantity: 1))
        XCTAssertEqual(result.first?.quantity, 2); XCTAssertEqual(result.first?.estimatedPrice, 8); XCTAssertEqual(result.first?.status, .active)
        let records = try HistoryRecord.load(items: result, logs: ModelContext(container).fetch(FetchDescriptor<OperationLog>()))
        XCTAssertEqual(records.first?.item.quantity, 1); XCTAssertEqual(records.first?.item.estimatedPrice, 4)
        XCTAssertTrue(try service.undo())
        let restored = try service.execute(.query); XCTAssertEqual(restored, [original]); XCTAssertTrue(try service.undo())
        let discarded = try service.execute(.discard(original.id, quantity: 2))
        XCTAssertEqual(discarded.first?.quantity, 1); XCTAssertEqual(discarded.first?.estimatedPrice, 4)
        XCTAssertThrowsError(try service.execute(.consume(original.id, quantity: 2)))
        var fractional = ItemSnapshot(TrackedItem(name: "Oats", category: .food, icon: "food", lifespanDays: 7))
        fractional.quantity = 0.3
        try service.execute(.add(fractional))
        try service.execute(.consume(fractional.id, quantity: 0.1))
        let finished = try service.execute(.consume(fractional.id, quantity: 0.2))
        XCTAssertEqual(finished.first(where: { $0.id == fractional.id })?.status, .consumed)
    }
    func testAIRequestIDPreventsReplayAfterSaveOrUndo() throws {
        let container = SharedModelContainer.inMemory(); let service = ItemOperations(container: container)
        let snapshot = ItemSnapshot(TrackedItem(name: "Milk", category: .food, icon: "milk", lifespanDays: 7))
        let id = UUID()
        try service.execute(.add(snapshot), requestID: id)
        try service.execute(.add(snapshot), requestID: id)
        XCTAssertEqual(try ModelContext(container).fetchCount(FetchDescriptor<TrackedItem>()), 1)
        XCTAssertTrue(try service.undo())
        try service.execute(.add(snapshot), requestID: id)
        XCTAssertEqual(try ModelContext(container).fetchCount(FetchDescriptor<TrackedItem>()), 0)
    }
    func testMapperExecutesSixOperationsAndGatesAmbiguity() throws {
        let inventory = InventoryViewModel(defaults: try defaults()); let container = SharedModelContainer.inMemory()
        inventory.connect(to: container, seed: false)
        var gear = item("Filter"); gear.category = .gear
        func pending(_ kind: OperationDTO.Kind, target: UUID? = nil, changes: OperationDTO.Changes? = nil, value: WorkerItemDTO? = nil) -> PendingOperation {
            PendingOperation(operation: OperationDTO(operation: kind, targetId: target, targetName: target == nil ? nil : "Filter", quantity: nil,
                item: value, changes: changes, query: kind == .Query ? "What remains?" : nil, requiresConfirmation: false, clarification: nil), timezone: "UTC")
        }
        XCTAssertTrue(OperationPlanner.apply(pending(.Add, value: gear), inventory: inventory))
        let id = try XCTUnwrap(inventory.items.first?.id)
        XCTAssertTrue(OperationPlanner.apply(pending(.Update, target: id, changes: .init(storageLocation: .household)), inventory: inventory))
        XCTAssertFalse(OperationPlanner.apply(pending(.Consume, target: id), inventory: inventory))
        XCTAssertTrue(OperationPlanner.apply(pending(.Consume, target: id), inventory: inventory, confirmed: true))
        XCTAssertTrue(OperationPlanner.apply(pending(.Reset, target: id), inventory: inventory, confirmed: true))
        XCTAssertTrue(OperationPlanner.apply(pending(.Discard, target: id), inventory: inventory, confirmed: true))
        XCTAssertTrue(OperationPlanner.apply(pending(.Query), inventory: inventory))
        let ambiguous = pending(.Update, changes: .init(storageLocation: .freezer))
        XCTAssertTrue(OperationPlanner.requiresReview(ambiguous, rootRequiresConfirmation: false, inventory: inventory.items))
        XCTAssertFalse(OperationPlanner.apply(ambiguous, inventory: inventory, confirmed: true))
    }
    func testOCRFallbackDoesNotInventExpiryAndFiltersReceiptTotals() {
        let rows = LocalOCRFallback.items(from: "Milk\nTAX 1.25\nTOTAL 8.95\nEXP 2027-01-01")
        XCTAssertEqual(rows.map(\.name), ["Milk"])
        XCTAssertTrue(rows.allSatisfy { $0.needsReview && $0.expiryDate == nil && $0.dateSource == .none })
    }
    func testPrintedAndReceiptDatesStayDistinctAndUseLocalEndOfDay() throws {
        var source = item(); source.cycleDays = nil; source.dateSource = .receipt_purchase; source.purchaseDate = "2026-12-04"
        XCTAssertNil(ReviewItem(source: source, timezone: "UTC").trackingEnd)
        XCTAssertNil(WorkerDates.endOfDay("2026-02-30", timezone: "UTC"))
        source.dateSource = .printed_expiry; source.expiryDate = "2027-01-31"
        let review = ReviewItem(source: source, timezone: "America/New_York", now: Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertTrue(review.isValid)
        let snapshot = try review.snapshot()
        XCTAssertEqual(snapshot.dateBasisRaw, DateBasis.actual.rawValue)
        let saved = try JSONDecoder().decode(WorkerItemDTO.self, from: XCTUnwrap(snapshot.sourceMetadata))
        XCTAssertEqual(saved.dateSource, .printed_expiry)
    }
    func testCaptureNetworkFailurePersistsCompressedImageAndFallback() async throws {
        let directory = try folder()
        let drafts = DraftStore(directory: directory)
        let memory = CorrectionMemoryStore(url: directory.appendingPathComponent("corrections.data"))
        let model = CaptureSessionModel(store: drafts, corrections: memory)
        await model.connect(client: FailingAI())
        let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).jpegData(withCompressionQuality: 0.7) { context in
            UIColor.white.setFill(); context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }
        await model.enqueue(image)
        await model.waitUntilIdle()
        let recovered = try await DraftStore(directory: directory).captures()
        XCTAssertEqual(recovered.count, 1)
        XCTAssertEqual(recovered.first?.status, .failed)
        XCTAssertNotNil(recovered.first?.imageData)
        XCTAssertFalse(recovered.first?.message?.isEmpty ?? true)
    }
    func testMalformedOperationCannotDecodeAsExecutablePlan() {
        for json in [
            "{\"operation\":\"Delete\",\"requiresConfirmation\":false}",
            "{\"operation\":\"Add\",\"requiresConfirmation\":false}",
            "{\"operation\":\"Update\",\"targetName\":\"Milk\",\"changes\":{},\"requiresConfirmation\":false}"
        ] {
            XCTAssertThrowsError(try JSONDecoder().decode(OperationDTO.self, from: Data(json.utf8)))
        }
    }

}
