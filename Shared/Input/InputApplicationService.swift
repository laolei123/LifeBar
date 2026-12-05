import Foundation
import SwiftData

/// Retains the user's draft across offline/provider/validation failures. No live provider ships in Phase 1.5.
@MainActor
final class InputApplicationService {
    private let drafts: InputDraftStore
    private let coordinator: InputCoordinator
    private let operations: ItemOperations
    init(drafts: InputDraftStore, coordinator: InputCoordinator, container: ModelContainer) {
        self.drafts = drafts; self.coordinator = coordinator
        operations = ItemOperations(container: container)
    }
    func propose(draft: InputDraft, request: CloudInputRequest, providers: [any IntelligentInputProvider]) async throws -> InputProposal {
        guard draft.id == request.id else { throw InputValidator.Failure.invalidResponse }
        try await drafts.save(draft)
        let data = try await coordinator.propose(request, providers: providers)
        let proposal = try InputValidator.decodeCloudResponse(data)
        guard proposal.method == draft.method else { throw InputValidator.Failure.invalidResponse }
        return proposal
    }
    enum ApplyResult: Equatable { case applied(draftCleanupPending: Bool), alreadyApplied }
    @discardableResult
    func apply(_ proposal: InputProposal, confirmed: Bool = false, at now: Date = .now) async throws -> ApplyResult {
        if try operations.hasApplied(proposal.requestID) {
            do { try await drafts.remove(proposal.requestID) } catch { /* Keep the recoverable draft; receipt prevents replay. */ }
            return .alreadyApplied
        }
        let inventory = try operations.execute(.query)
        let commands = try InputValidator.commands(proposal, inventory: inventory, confirmed: confirmed, at: now)
        try operations.executeBatch(commands, at: now, requestID: proposal.requestID)
        // A cleanup failure must not report that the already-committed database transaction failed.
        // The durable operation receipt protects against reapplying a recovered draft.
        do { try await drafts.remove(proposal.requestID); return .applied(draftCleanupPending: false) }
        catch { return .applied(draftCleanupPending: true) }
    }
}
