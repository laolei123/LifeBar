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
    var isConnected: Bool { container != nil }
    var widgetStatus: String?
    @ObservationIgnored private var bridge: WidgetSnapshotStore?
    @ObservationIgnored private var notifications: NotificationManager?
    @ObservationIgnored private var reloadWidgets: () -> Void = {}
    var errorMessage: String?
    var toast: Toast?
    private(set) var lastShareCard: ShareCardPayload?
    @ObservationIgnored private var container: ModelContainer?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .appGroup) { self.defaults = defaults }

    func connect(to container: ModelContainer, seed: Bool = true, bridge: WidgetSnapshotStore? = nil, notifications: NotificationManager? = nil, reloadWidgets: @escaping () -> Void = {}) {
        guard self.container == nil else { return }
        self.container = container
        self.bridge = bridge; self.notifications = notifications; self.reloadWidgets = reloadWidgets
        do {
            if seed { try SampleFridgeSeeder.seedIfNeeded(in: ModelContext(container), defaults: defaults) }
            reload()
            reconcileWidgetActions()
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
            publishSnapshot()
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
    private func publishSnapshot() {
        let projection = items.filter { $0.status == .active }.map { WidgetItem($0) }
        notifications?.updateInventory(projection)
        guard let bridge else { return }
        let raw = defaults.string(forKey: DefaultsKey.selectedTheme)
        let theme: WidgetTheme = raw == AppTheme.pixel.rawValue || raw == "pixel" ? .pixel : .minimalist
        do {
            try bridge.write(WidgetSnapshot(items: projection, theme: theme))
            widgetStatus = bridge.isShared ? nil : "Widget preview only: App Group is unavailable."
            reloadWidgets()
        } catch { widgetStatus = "Could not update widgets: \(error.localizedDescription)" }
    }
    func updateWidgetTheme(_ theme: WidgetTheme) {
        guard let bridge else { return }
        do { try bridge.updateTheme(theme); reloadWidgets() }
        catch { widgetStatus = error.localizedDescription }
    }
    func foreground() { reload(); reconcileWidgetActions(); notifications?.refresh() }
    func reconcileWidgetActions() {
        guard let bridge, bridge.isShared else { return }
        do {
            for action in try bridge.pending() {
                if hasAIRequest(action.id) { try bridge.acknowledge(action); continue }
                guard let item = items.first(where: { $0.id == action.itemID && $0.status == .active }),
                      try WidgetItem(item).stateToken() == action.expectedToken,
                      Date.now >= item.createdAt,
                      (action.kind == .consume ? item.lifeBarType == .expiry : item.lifeBarType == .cycle) else {
                    try bridge.reject(action)
                    errorMessage = "A queued widget action was not applied because its batch changed. Review the item and try again."
                    continue
                }
                let command: ItemOperations.Command = action.kind == .consume ? .consume(item.id) : .reset(item.id)
                guard performAI(command, requestID: action.id, message: action.kind == .consume ? "Widget item consumed" : "Widget cycle reset") else { break }
                try bridge.acknowledge(action)
            }
            publishSnapshot()
        } catch { errorMessage = "Could not reconcile widget actions: \(error.localizedDescription)" }
    }

}
