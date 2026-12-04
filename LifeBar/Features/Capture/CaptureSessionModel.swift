import Foundation
import Observation

@MainActor
@Observable
final class CaptureSessionModel {
    private(set) var drafts: [CaptureDraft] = []
    private(set) var busy = false
    private(set) var ready = false
    var message: String?
    @ObservationIgnored private let store: DraftStore
    @ObservationIgnored private let corrections: CorrectionMemoryStore
    @ObservationIgnored private let processor = ImageProcessor()
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var loaded = false
    private(set) var committing: Set<UUID> = []
    @ObservationIgnored private var client: (any LifeBarAPI)?
    init(store: DraftStore, corrections: CorrectionMemoryStore) { self.store = store; self.corrections = corrections }
    func connect(client: (any LifeBarAPI)?) async {
        self.client = client
        guard !loaded else { return }; loaded = true
        defer { ready = true }
        do {
            drafts = try await store.captures()
            // Interrupted sessions are recovered for explicit retry, never charged automatically.
            for index in drafts.indices where drafts[index].status == .processing || drafts[index].status == .queued {
                drafts[index].status = .failed; drafts[index].message = "Interrupted capture recovered. Retry when ready."
                try await store.save(drafts[index])
            }
        } catch { message = "Could not recover drafts: \(error.localizedDescription)" }
    }
    func enqueue(_ data: Data) async {
        guard data.count <= 25_000_000 else { message = "Choose an image under 25 MB for on-device processing."; return }
        guard drafts.filter({ $0.status != .complete }).count < 24 else { message = "Review or remove saved drafts before taking more photos."; return }
        var draft = CaptureDraft(); draft.imageData = data
        drafts.append(draft)
        do { try await store.save(draft); startQueue() }
        catch { drafts.removeAll { $0.id == draft.id }; message = "Photo was not saved: \(error.localizedDescription)" }
    }
    func retry(_ id: UUID) async {
        guard let i = drafts.firstIndex(where: { $0.id == id }), !drafts[i].rows.contains(where: \.committed) else {
            message = "This draft already has confirmed items. Review its remaining rows instead."; return
        }
        drafts[i].status = .queued
        do { try await store.save(drafts[i]); startQueue() }
        catch { message = error.localizedDescription }
    }
    func waitUntilIdle() async { if let worker { await worker.value } }

    private func startQueue() {
        guard worker == nil else { return }
        worker = Task { [weak self] in
            guard let self else { return }
            await self.drain()
        }
    }
    private func drain() async {
        busy = true
        defer { busy = false; worker = nil }
        while let next = drafts.first(where: { $0.status == .queued }) {
            var draft = next; draft.status = .processing
            do {
                try await persist(draft)
                guard let raw = draft.imageData else { throw AIClientError.invalidResponse }
                let processed = try await processor.process(raw)
                draft.imageData = processed.jpeg; draft.ocrText = processed.text; draft.message = processed.ocrWarning
                // Save local OCR before network work, preserving an immediate fallback.
                draft.rows = LocalOCRFallback.items(from: processed.text).map { ReviewItem(source: $0, timezone: draft.timezone) }
                try await persist(draft)
                do {
                    guard let client else { throw AIClientError.configuration }
                    let response = try await client.parseVision(imageData: processed.jpeg, locale: Locale.current.identifier,
                        timezone: draft.timezone, localOcrHint: processed.text)
                    var rows: [ReviewItem] = []
                    for item in response.data.items {
                        var row = ReviewItem(source: try await corrections.apply(to: item), timezone: draft.timezone)
                        row.originalName = item.name
                        rows.append(row)
                    }
                    draft.rows = rows; draft.provider = response.meta.providerUsed; draft.message = nil; draft.status = .review
                } catch {
                    draft.message = error.localizedDescription + " " + (processed.text.isEmpty ? "Add a manual review row or retry cloud parsing." : "Local OCR suggestions are available for manual review.")
                    draft.status = .failed
                }
                try await persist(draft)
            } catch {
                draft.status = .failed; draft.message = error.localizedDescription
                do { try await persist(draft) } catch { message = "Could not save draft: \(error.localizedDescription)" }
            }
        }
    }
    private func persist(_ draft: CaptureDraft) async throws {
        var updated = draft
        if let index = drafts.firstIndex(where: { $0.id == draft.id }) {
            updated.revision = drafts[index].revision + 1
            drafts[index] = updated
        }
        try await store.save(updated)
    }
    func update(_ row: ReviewItem, draftID: UUID) async {
        guard var draft = drafts.first(where: { $0.id == draftID }), let i = draft.rows.firstIndex(where: { $0.id == row.id }),
              (draft.status == .review || draft.status == .failed), !committing.contains(draft.id) else { return }
        draft.rows[i] = row
        do { try await persist(draft) } catch { message = error.localizedDescription }
    }
    func addManualRow(_ id: UUID) async {
        guard var draft = drafts.first(where: { $0.id == id }), (draft.status == .review || draft.status == .failed), !committing.contains(draft.id) else { return }
        let source = WorkerItemDTO(name: "", quantity: 1, category: .food, storageLocation: .fridge, priceUSD: nil,
            cycleDays: nil, dateSource: .none, expiryDate: nil, purchaseDate: nil, dateEvidence: nil,
            uncertainFields: ["name", "expiryDate"], needsReview: true)
        draft.rows.append(ReviewItem(source: source, timezone: draft.timezone))
        do { try await persist(draft) } catch { message = error.localizedDescription }
    }
    func confirm(_ id: UUID, inventory: InventoryViewModel) async {
        guard !committing.contains(id), var draft = drafts.first(where: { $0.id == id }), (draft.status == .review || draft.status == .failed), !committing.contains(draft.id) else { return }
        committing.insert(id); defer { committing.remove(id) }
        let remaining = draft.rows.filter { !$0.committed }
        guard !remaining.isEmpty, remaining.allSatisfy(\.isValid) else { message = "Set a name, quantity and valid tracking dates on every remaining row."; return }
        for index in draft.rows.indices where !draft.rows[index].committed {
            do {
                let row = draft.rows[index]
                let snapshot = try row.snapshot()
                guard inventory.performAI(.add(snapshot), requestID: row.id, message: "Scanned item added") else { return }
                draft.rows[index].committed = true
                try await persist(draft) // Stable request/row IDs make recovery idempotent.
                do { try await corrections.remember(original: row.originalName, corrected: row.source) }
                catch { message = "Item saved, but correction memory could not be updated: \(error.localizedDescription)" }
            } catch { message = error.localizedDescription; return }
        }
        draft.status = .complete
        do { try await persist(draft) } catch { message = error.localizedDescription }
    }
    func remove(_ id: UUID) async {
        guard let draft = drafts.first(where: { $0.id == id }), draft.status != .processing, !committing.contains(draft.id) else { return }
        drafts.removeAll { $0.id == id }
        do { try await store.remove(id) }
        catch { drafts.append(draft); drafts.sort { $0.createdAt < $1.createdAt }; message = error.localizedDescription }
    }
}
