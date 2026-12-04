import Foundation

enum WorkerEndpoint: String, Codable, Sendable { case vision, nl }
enum WorkerDateSource: String, Codable, CaseIterable, Sendable { case printed_expiry, receipt_purchase, estimated, none }
struct InventorySummaryDTO: Codable, Sendable { let id: UUID; let name: String }
struct WorkerItemDTO: Codable, Equatable, Sendable {
    var name: String
    var quantity: Double
    var category: ItemCategory
    var storageLocation: StorageLocation
    var priceUSD: Double?
    var cycleDays: Int?
    var dateSource: WorkerDateSource
    var expiryDate: String?
    var purchaseDate: String?
    var dateEvidence: String?
    var uncertainFields: [String]
    var needsReview: Bool
}
struct VisionResultDTO: Codable, Sendable { let documentType: String; let items: [WorkerItemDTO] }
struct NLResultDTO: Codable, Sendable {
    let operations: [OperationDTO]
    let requiresConfirmation: Bool
    let clarification: String?
}
struct OperationDTO: Codable, Sendable {
    enum Kind: String, Codable, Sendable { case Add, Update, Consume, Discard, Reset, Query }
    struct Changes: Codable, Sendable {
        var name: String?
        var quantity: Double?
        var storageLocation: StorageLocation?
        var isFrozen: Bool?
    }
    let operation: Kind
    var targetId: UUID?
    let targetName: String?
    var quantity: Double?
    var item: WorkerItemDTO?
    let changes: Changes?
    let query: String?
    let requiresConfirmation: Bool
    let clarification: String?
}
struct WorkerMetadata: Codable, Sendable { let providerUsed: String; let requestId: String }
struct WorkerEnvelope<Value: Codable & Sendable>: Codable, Sendable { let data: Value; let meta: WorkerMetadata }
struct HealthDTO: Codable, Sendable { let status: String; let service: String; let timestamp: String }
struct WorkerErrorEnvelope: Decodable { struct Detail: Decodable { let code: String; let message: String; let requestId: String }; let error: Detail }

struct QuotaSnapshot: Codable, Equatable, Sendable {
    let remaining: Int
    let limit: Int
    let reset: Date
    var providerUsed: String?
    static func parse(_ response: HTTPURLResponse) -> QuotaSnapshot? {
        guard let rawRemaining = response.value(forHTTPHeaderField: "X-Quota-Remaining"), let remaining = Int(rawRemaining),
              let rawLimit = response.value(forHTTPHeaderField: "X-Quota-Limit"), let limit = Int(rawLimit),
              limit > 0, remaining >= 0, remaining <= limit,
              let rawReset = response.value(forHTTPHeaderField: "X-Quota-Reset") else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let fractional = formatter.date(from: rawReset)
        formatter.formatOptions = [.withInternetDateTime]
        guard let reset = fractional ?? formatter.date(from: rawReset) else { return nil }
        return QuotaSnapshot(remaining: remaining, limit: limit, reset: reset, providerUsed: nil)
    }
}

enum AIClientError: LocalizedError, Equatable {
    case configuration, offline, timedOut, invalidResponse, payloadTooLarge
    case http(Int, String, String, TimeInterval?)
    case authentication(String)
    var errorDescription: String? {
        switch self {
        case .configuration: "Configure an HTTPS Worker URL and device verification service in AI Settings. Your draft is saved."
        case .offline: "You’re offline. Your draft is saved; local OCR and text editing remain available."
        case .timedOut: "Parsing timed out. Your draft is saved. Retry when ready."
        case .invalidResponse: "The service returned an invalid response. Your draft is saved."
        case .payloadTooLarge: "This image is too large. Choose a smaller image."
        case .http(let status, _, let message, _): status == 429 ? "Cloud quota or rate limit reached. \(message) Your draft is saved." : message
        case .authentication(let message): message
        }
    }
}

extension OperationDTO {
    private enum CodingKeys: String, CodingKey {
        case operation, targetId, targetName, quantity, item, changes, query, requiresConfirmation, clarification
    }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        operation = try values.decode(Kind.self, forKey: .operation)
        targetId = try values.decodeIfPresent(UUID.self, forKey: .targetId)
        targetName = try values.decodeIfPresent(String.self, forKey: .targetName)
        quantity = try values.decodeIfPresent(Double.self, forKey: .quantity)
        item = try values.decodeIfPresent(WorkerItemDTO.self, forKey: .item)
        changes = try values.decodeIfPresent(Changes.self, forKey: .changes)
        query = try values.decodeIfPresent(String.self, forKey: .query)
        requiresConfirmation = try values.decode(Bool.self, forKey: .requiresConfirmation)
        clarification = try values.decodeIfPresent(String.self, forKey: .clarification)
        let valid: Bool
        switch operation {
        case .Add: valid = item != nil
        case .Query: valid = query?.isEmpty == false
        case .Update: valid = targetName?.isEmpty == false && changes.map { $0.name != nil || $0.quantity != nil || $0.storageLocation != nil || $0.isFrozen != nil } == true
        case .Consume, .Discard, .Reset: valid = targetName?.isEmpty == false
        }
        guard valid else { throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Malformed operation payload")) }
    }
}
