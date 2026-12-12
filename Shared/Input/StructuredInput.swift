import Foundation

enum InputMethod: String, Codable, Sendable {
    case photo, multipleObjects, continuousDateOCR, barcode, receipt, list, voice, naturalLanguage, manual
}
enum InputAction: String, Codable, Sendable {
    case add, purchase, update, consume, discard, query, open, storage, partialConsume, calibrate, replenish, usage, completeCycle, category, stillHere
}
struct ItemMetadataPatch: Codable, Sendable {
    var name: String? = nil
    var brand: String? = nil
    var notes: String? = nil
    var proposedDates: [LifecycleDate] = []
}
struct StructuredIntent: Codable, Sendable {
    var action: InputAction
    var targetIDs: [UUID] = []
    var item: ItemSnapshot? = nil
    var patch: ItemMetadataPatch? = nil
    var amount: Double? = nil
    var quantity: Sourced<ValueRange>? = nil
    var initialQuantity: Sourced<Double>? = nil
    var storage: StorageState? = nil
    var category: ItemCategory? = nil
    var customCategory: String? = nil
    var occurredAt: Date? = nil
    var completionOutcome: CompletionOutcome? = nil
    var requiresConfirmation: Bool = false
    var clarification: String? = nil
}
struct InputProposal: Codable, Sendable {
    var requestID: UUID
    var method: InputMethod
    var intents: [StructuredIntent]
}

/// All adapters use the same validation boundary; no provider receives a ModelContext.
@MainActor
enum InputValidator {
    enum Failure: Error { case confirmationRequired, invalidResponse, excludedFromMVP }
    static func commands(_ proposal: InputProposal, inventory: [ItemSnapshot], confirmed: Bool = false, at now: Date = .now) throws -> [ItemOperations.Command] {
        guard !proposal.intents.isEmpty, proposal.intents.count <= 200 else { throw Failure.invalidResponse }
        let discarded = Set(proposal.intents.filter { $0.action == .discard }.flatMap(\.targetIDs))
        guard confirmed || discarded.count <= 1 else { throw Failure.confirmationRequired }
        let duplicateGroups = Dictionary(grouping: inventory.filter { $0.statusRaw == "active" }, by: {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        })
        let ambiguousIDs = Set(duplicateGroups.values.filter { $0.count > 1 }.flatMap { $0.map(\.id) })
        let known = Set(inventory.map(\.id))
        var commands: [ItemOperations.Command] = []
        for intent in proposal.intents {
            guard ![InputAction.partialConsume, .calibrate, .usage].contains(intent.action),
                  intent.amount == nil, intent.quantity == nil, intent.initialQuantity == nil else { throw Failure.excludedFromMVP }
            guard intent.occurredAt.map({ $0 <= now && $0 >= .distantPast }) ?? true else { throw Failure.invalidResponse }
            let broad = intent.targetIDs.count > 1 && [.consume, .discard, .update].contains(intent.action)
            guard confirmed || (!intent.requiresConfirmation && !broad) else { throw Failure.confirmationRequired }
            if intent.action == .add || intent.action == .purchase {
                guard let snapshot = intent.item, intent.targetIDs.isEmpty else { throw Failure.invalidResponse }
                try MVPScope.validateNewItem(snapshot.makeItem())
                try LifecycleValidation.validate(snapshot.makeItem().lifecycleRecord())
                var normalized = snapshot
                if proposal.method != .manual {
                    let record = try snapshot.makeItem().lifecycleRecord()
                    // App-recorded metadata comes from the local clock, never a generated timestamp.
                    normalized.createdAt = now
                    normalized.expiryDate = now // Compatibility column; real dates remain in the record.
                    normalized.cycleDays = record.recurrence.intervalDays?.value ?? 0
                    normalized.estimatedPrice = record.product.price?.value ?? 0
                    normalized.isFrozen = record.storage.condition == .frozen
                    normalized.frozenAt = normalized.isFrozen ? now : nil
                    normalized.isUnopened = record.openingState == .unopened
                }
                commands.append(intent.action == .purchase ? .recordPurchase(normalized) : .add(normalized))
                continue
            }
            if intent.action == .query { commands.append(.query); continue }
            guard !intent.targetIDs.isEmpty, Set(intent.targetIDs).count == intent.targetIDs.count,
                  intent.targetIDs.allSatisfy({ known.contains($0) }) else { throw Failure.invalidResponse }
            if !confirmed && proposal.method != .manual && intent.targetIDs.contains(where: { ambiguousIDs.contains($0) }) {
                throw Failure.confirmationRequired
            }
            for id in intent.targetIDs {
                switch intent.action {
                case .consume: commands.append(.complete(id, happenedAt: intent.occurredAt, outcome: intent.completionOutcome ?? .usedUp))
                case .discard: commands.append(.discard(id))
                case .open: commands.append(.openOn(id, intent.occurredAt ?? now))
                case .completeCycle, .replenish: commands.append(.reset(id))
                case .stillHere: commands.append(.seen(id))
                case .partialConsume, .usage, .calibrate: throw Failure.excludedFromMVP
                case .storage:
                    guard let value = intent.storage else { throw Failure.invalidResponse }
                    commands.append(.storage(id, value))
                case .category:
                    guard let value = intent.category else { throw Failure.invalidResponse }
                    commands.append(.category(id, value, intent.customCategory))
                case .update:
                    guard intent.targetIDs.count == 1 else { throw Failure.invalidResponse }
                    if let patch = intent.patch, intent.item == nil {
                        guard let existing = inventory.first(where: { $0.id == id }) else { throw Failure.invalidResponse }
                        let item = existing.makeItem()
                        var record = try item.lifecycleRecord()
                        if let name = patch.name { item.name = name }
                        if let brand = patch.brand { record.product.brand = brand }
                        if let notes = patch.notes { record.product.notes = notes }
                        // New proposals append evidence; they cannot erase an existing printed label.
                        for date in patch.proposedDates {
                            guard !record.dates.contains(where: { $0.id == date.id }) else { throw Failure.invalidResponse }
                            record.dates.append(date)
                        }
                        try item.setLifecycleRecord(record)
                        commands.append(.update(ItemSnapshot(item)))
                    } else if proposal.method == .manual, let item = intent.item, item.id == id {
                        guard let before = inventory.first(where: { $0.id == id }) else { throw Failure.invalidResponse }
                        try MVPScope.validateUpdate(before: before.makeItem().lifecycleRecord(), after: item.makeItem().lifecycleRecord())
                        commands.append(.update(item))
                    } else { throw Failure.invalidResponse }
                case .add, .purchase, .query: throw Failure.invalidResponse
                }
            }
        }
        return commands
    }
    /// Cloud adapters cannot assert user confirmation or introduce a trusted printed/manufacturer source.
    /// Confirmation must happen locally after the user sees the evidence.
    static func decodeCloudResponse(_ data: Data) throws -> InputProposal {
        guard data.count <= 2 * 1_024 * 1_024 else { throw Failure.invalidResponse }
        let proposal = try JSONDecoder().decode(InputProposal.self, from: data)
        guard !proposal.intents.isEmpty, proposal.intents.count <= 200 else { throw Failure.invalidResponse }
        guard proposal.method != .manual else { throw Failure.invalidResponse }
        func check(_ evidence: Evidence) throws {
            guard evidence.verification != .verified, !evidence.userConfirmed,
                  ![DataSource.localRule, .manufacturer, .officialGuidance, .barcode, .historical, .legacy].contains(evidence.source)
            else { throw Failure.invalidResponse }
            if evidence.source == .printedProduct {
                guard evidence.verification == .needsConfirmation else { throw Failure.invalidResponse }
            }
        }
        for intent in proposal.intents {
            if intent.action == .update && intent.item != nil { throw Failure.invalidResponse }
            for date in intent.patch?.proposedDates ?? [] { try check(date.evidence) }
            for evidence in [intent.quantity?.evidence, intent.initialQuantity?.evidence, intent.storage?.evidence].compactMap({ $0 }) { try check(evidence) }
            if let snapshot = intent.item {
                guard snapshot.lifecycleData != nil, !snapshot.isSample, snapshot.photoData == nil, snapshot.imageAssetID == nil else { throw Failure.invalidResponse }
                let record = try snapshot.makeItem().lifecycleRecord()
                try MVPScope.validateNewItem(snapshot.makeItem())
                try LifecycleValidation.validate(record)
                guard record.completion == nil, record.lastSeenAt == nil,
                      record.recurrence.completionDates == nil, record.recurrence.useCompletionHistory != true,
                      record.revision == 0, record.updatedAt == nil, record.events.isEmpty,
                      record.consumption.completedPeriods.isEmpty, record.consumption.calibrations.isEmpty,
                      !record.usage.baselineKnown, record.openedAt == nil,
                      record.consumption.lastCalibration == nil, record.consumption.periodStartedAt == nil,
                      record.recurrence.lastCompleted == nil else { throw Failure.invalidResponse }
                for evidence in record.allEvidence { try check(evidence) }
            }
        }
        return proposal
    }
}

struct DateObservation: Equatable, Sendable {
    var productID: UUID?
    var labelText: String
    var date: CivilDate?
    var ocrQuality: Double
    var possibleProductIDs: [UUID]
    var needsConfirmation: Bool {
        productID == nil || possibleProductIDs.count != 1 || possibleProductIDs.first != productID ||
            date?.start() == nil || !ocrQuality.isFinite || !(0.9...1).contains(ocrQuality)
    }
}
/// Native OCR/barcode implementations plug in later. Ambiguous associations cannot silently attach a date.
protocol LocalRecognitionProviding: Sendable {
    func recognize(imageReference: URL) async throws -> [DateObservation]
}

struct CloudInputRequest: Sendable {
    var id: UUID
    var text: String
    var containsSensitiveInformation: Bool
    var explicitConsent: Bool
}
protocol IntelligentInputProvider: Sendable {
    func propose(_ request: CloudInputRequest) async throws -> Data
}
struct CloudInputPolicy: Sendable {
    var timeoutSeconds: Double = 12
    var maxAttempts: Int = 2
    var maxRequestsPerSession: Int = 5
}
/// Provider-independent orchestration. Real providers/attestation/cost telemetry are not implemented here.
actor InputCoordinator {
    enum Failure: Error, Equatable { case sensitiveConsentRequired, duplicateRequest, budgetExceeded, timeout, unavailable }
    private var inFlight = Set<UUID>()
    private var completed = Set<UUID>()
    private var requestsUsed = 0
    private let policy: CloudInputPolicy
    init(policy: CloudInputPolicy = CloudInputPolicy()) { self.policy = policy }
    func propose(_ request: CloudInputRequest, providers: [any IntelligentInputProvider]) async throws -> Data {
        guard !request.containsSensitiveInformation || request.explicitConsent else { throw Failure.sensitiveConsentRequired }
        guard !inFlight.contains(request.id), !completed.contains(request.id) else { throw Failure.duplicateRequest }
        guard requestsUsed < policy.maxRequestsPerSession else { throw Failure.budgetExceeded }
        guard policy.timeoutSeconds.isFinite, policy.timeoutSeconds > 0, policy.timeoutSeconds <= 120 else { throw Failure.unavailable }
        inFlight.insert(request.id)
        defer { inFlight.remove(request.id) }
        var lastError: Error = Failure.unavailable
        for provider in providers.prefix(max(0, policy.maxAttempts)) {
            try Task.checkCancellation()
            guard requestsUsed < policy.maxRequestsPerSession else { throw Failure.budgetExceeded }
            requestsUsed += 1
            do {
                let timeout = UInt64(policy.timeoutSeconds * 1_000_000_000)
                let result = try await withThrowingTaskGroup(of: Data.self) { group in
                    group.addTask { try await provider.propose(request) }
                    group.addTask { try await Task.sleep(nanoseconds: timeout); throw Failure.timeout }
                    defer { group.cancelAll() }
                    guard let first = try await group.next() else { throw Failure.unavailable }
                    return first
                }
                // Structured validation also participates in fallback. Trust is checked on the main actor.
                let proposal = try await InputValidator.decodeCloudResponse(result)
                guard proposal.requestID == request.id else { throw InputValidator.Failure.invalidResponse }
                completed.insert(request.id)
                return result
            } catch is CancellationError { throw CancellationError() }
            catch { lastError = error }
        }
        throw lastError
    }
}
