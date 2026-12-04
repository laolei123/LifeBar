import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class InventoryViewModel {
    struct Toast: Identifiable { let id = UUID(); let message: String }
    private(set) var items: [ItemSnapshot] = []
    private(set) var history: [HistoryRecord] = []
    private(set) var undoneAIRequests: Set<UUID> = []
    var errorMessage: String?
    var toast: Toast?
    private(set) var lastShareCard: ShareCardPayload?
    @ObservationIgnored private var container: ModelContainer?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .appGroup) { self.defaults = defaults }

    func connect(to container: ModelContainer, seed: Bool = true) {
        guard self.container == nil else { return }
        self.container = container
        do {
            if seed { try SampleFridgeSeeder.seedIfNeeded(in: ModelContext(container), defaults: defaults) }
            reload()
        } catch { errorMessage = error.localizedDescription }
    }

    /// Passive redraws never create Query logs that could obscure the last Undo.
    func reload() {
        guard let container else { return }
        do {
            let context = ModelContext(container)
            let loaded = try context.fetch(FetchDescriptor<TrackedItem>()).map(ItemSnapshot.init)
            let logs = try context.fetch(FetchDescriptor<OperationLog>())
            let records = try HistoryRecord.load(items: loaded, logs: logs)
            items = loaded
            history = records
            undoneAIRequests = Set(logs.filter(\.undone).compactMap(\.requestID))
        }
        catch { errorMessage = error.localizedDescription }
    }

    @discardableResult
    func perform(_ command: ItemOperations.Command, message: String) -> Bool {
        run(message: message) { service in _ = try service.execute(command) }
    }

    @discardableResult
    func freeze(_ item: ItemSnapshot) -> Bool {
        run(message: item.isFrozen ? "Countdown resumed" : "Countdown paused") {
            try $0.setFrozen(!item.isFrozen, id: item.id)
        }
    }

    @discardableResult
    func open(_ item: ItemSnapshot) -> Bool {
        run(message: "Opened countdown started") { try $0.open(id: item.id) }
    }

    func hasAIRequest(_ id: UUID) -> Bool {
        guard let container else { return false }
        do { return try ModelContext(container).fetchCount(FetchDescriptor<OperationLog>(predicate: #Predicate { $0.requestID == id })) > 0 }
        catch { errorMessage = error.localizedDescription; return false }
    }

    @discardableResult
    func performAI(_ command: ItemOperations.Command, requestID: UUID, message: String) -> Bool {
        run(message: message) { _ = try $0.execute(command, requestID: requestID) }
    }
    @discardableResult
    func patchAI(id: UUID, patch: ItemOperations.Patch, requestID: UUID) -> Bool {
        run(message: "Item updated") { try $0.applyPatch(id: id, patch: patch, requestID: requestID) }
    }

    private func run(message: String, action: (ItemOperations) throws -> Void) -> Bool {
        guard let container else { return false }
        do {
            let previous = Set(history.map(\.id))
            try action(ItemOperations(container: container))
            reload()
            lastShareCard = history.first(where: { !previous.contains($0.id) }).flatMap { ShareCardPayload.item($0) }
            toast = Toast(message: message)
            return true
        } catch {
            errorMessage = "The change could not be saved. \(error.localizedDescription)"
            return false
        }
    }

    func undo() {
        guard let container else { return }
        do {
            _ = try ItemOperations(container: container).undo()
            toast = nil
            lastShareCard = nil
            reload()
        } catch { errorMessage = "Undo could not be completed. \(error.localizedDescription)" }
    }

    func resetSamples() {
        guard let container else { return }
        let context = ModelContext(container)
        context.autosaveEnabled = false
        do {
            let samples = try context.fetch(FetchDescriptor(predicate: TrackedItem.samplePredicate))
            let ids = Set(samples.map(\.id))
            for log in try context.fetch(FetchDescriptor<OperationLog>()) {
                if let id = log.itemID, ids.contains(id) { context.delete(log) }
            }
            for item in samples { context.delete(item) }
            // Seeder saves the whole context (deletions + new samples) together.
            try SampleFridgeSeeder.insertSamples(into: context)
            defaults.set(true, forKey: DefaultsKey.didSeedSampleFridge)
            defaults.set(true, forKey: DefaultsKey.isExploringSampleFridge)
            toast = nil
            lastShareCard = nil
            reload()
        } catch { context.rollback(); errorMessage = error.localizedDescription }
    }
}
