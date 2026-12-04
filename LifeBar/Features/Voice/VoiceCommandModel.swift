import Foundation
import Observation

@MainActor
@Observable
final class VoiceCommandModel {
    private(set) var draft = VoiceDraft()
    private(set) var parsing = false
    private(set) var ready = false
    var message: String?
    var queryResult: String?
    @ObservationIgnored private let store: DraftStore
    @ObservationIgnored private var client: (any LifeBarAPI)?
    @ObservationIgnored private var loaded = false
    init(store: DraftStore) { self.store = store }
    func connect(client: (any LifeBarAPI)?) async {
        self.client = client
        guard !loaded else { return }; loaded = true
        defer { ready = true }
        do { draft = try await store.voice() }
        catch { message = "Could not recover transcript: \(error.localizedDescription)" }
    }
    func edit(_ text: String) {
        draft.text = text; persistSoon()
    }
    private func persistSoon() {
        draft.revision += 1
        let saved = draft
        Task { do { try await store.saveVoice(saved) } catch { message = "Could not save transcript: \(error.localizedDescription)" } }
    }
    func parse(inventory: InventoryViewModel) async {
        guard !parsing, !draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard draft.text.count <= 8000 else { message = "Shorten the command to 8,000 characters before parsing. The full text remains saved."; return }
        // Reopening an unchanged plan never re-issues its commands with new IDs.
        if draft.parsedText == draft.text, !draft.operations.isEmpty { message = "Review the existing plan below."; return }
        parsing = true; message = nil
        defer { parsing = false }
        let text = draft.text
        do {
            draft.revision += 1; try await store.saveVoice(draft)
            guard let client else { throw AIClientError.configuration }
            let summary = inventory.items.filter { $0.status == .active }.sorted { $0.id.uuidString < $1.id.uuidString }
                .prefix(200).map { InventorySummaryDTO(id: $0.id, name: String($0.name.prefix(200))) }
            let response = try await client.parseNaturalLanguage(text: text, inventorySummary: summary, timezone: TimeZone.current.identifier)
            guard draft.text == text else { message = "The transcript changed. Parse the new text when ready."; return }
            let rootConfirmation = response.data.requiresConfirmation
            draft.rootConfirmation = rootConfirmation
            draft.parsedText = text
            draft.operations = response.data.operations.map { PendingOperation(operation: $0, timezone: TimeZone.current.identifier) }
            draft.revision += 1; try await store.saveVoice(draft)
            for index in draft.operations.indices {
                if !OperationPlanner.requiresReview(draft.operations[index], rootRequiresConfirmation: rootConfirmation, inventory: inventory.items) {
                    await apply(index: index, confirmed: false, inventory: inventory)
                }
            }
            message = response.data.clarification
        } catch { message = error.localizedDescription } // Raw text and any completed operations stay saved.
    }
    func selectTarget(_ id: UUID?, index: Int) {
        guard draft.operations.indices.contains(index) else { return }
        draft.operations[index].operation.targetId = id; persistSoon()
    }
    func updateReview(_ row: ReviewItem, index: Int) {
        guard draft.operations.indices.contains(index) else { return }
        draft.operations[index].reviewItem = row; persistSoon()
    }
    func apply(index: Int, confirmed: Bool, inventory: InventoryViewModel) async {
        guard draft.operations.indices.contains(index), !draft.operations[index].applied,
              draft.text == draft.parsedText else { return }
        let pending = draft.operations[index]
        let requires = OperationPlanner.requiresReview(pending, rootRequiresConfirmation: draft.rootConfirmation, inventory: inventory.items)
        guard confirmed || !requires else { message = "Review and confirm this operation first."; return }
        if OperationPlanner.apply(pending, inventory: inventory, rootRequiresConfirmation: draft.rootConfirmation, confirmed: confirmed) {
            draft.operations[index].applied = true
            if pending.operation.operation == .Query {
                queryResult = "\(inventory.items.filter { $0.status == .active }.count) active batches: " +
                    inventory.items.filter { $0.status == .active }.prefix(20).map(\.name).joined(separator: ", ")
            }
            draft.revision += 1
            do { try await store.saveVoice(draft) } catch { message = error.localizedDescription }
        }
    }
}
