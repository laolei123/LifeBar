import Foundation
import SwiftData

/// One serialized writer in the main app. Extensions submit requests; they must not write this store.
@MainActor
final class ItemOperations {
    enum Failure: LocalizedError {
        case missingItem, invalidState, invalidInput, undoConflict, confirmationRequired, duplicateRequest
        var errorDescription: String? {
            switch self {
            case .missingItem: "That item is no longer available. Review the selection."
            case .invalidState: "This action does not apply to the item's current state."
            case .invalidInput: "Check the name and dates, then try again."
            case .undoConflict: "These items changed. Review them before retrying."
            case .confirmationRequired: "Choose the items you mean before saving."
            case .duplicateRequest: "This change was already saved."
            }
        }
    }
    enum Command {
        case complete(UUID, happenedAt: Date?, outcome: CompletionOutcome), seen(UUID), openOn(UUID, Date)
        case add(ItemSnapshot), recordPurchase(ItemSnapshot), update(ItemSnapshot), consume(UUID), discard(UUID), reset(UUID), query
        case partialConsume(UUID, Double)
        case adjustQuantity(UUID, Sourced<ValueRange>)
        case calibrate(UUID, Sourced<ValueRange>)
        case replenish(UUID, Sourced<Double>?)
        case accumulateUsage(UUID, Double)
        case open(UUID), storage(UUID, StorageState), freeze(UUID, Bool)
        case category(UUID, ItemCategory, String?)
        case resetPrediction(UUID)
        /// Explicit confirmation and compatible quantities/dates are required. Purchases never auto-merge.
        case merge(target: UUID, source: UUID, confirmed: Bool)
    }
    private let container: ModelContainer
    private var context: ModelContext
    init(container: ModelContainer) {
        self.container = container
        context = ModelContext(container)
        context.autosaveEnabled = false
    }
    private func refresh() {
        context = ModelContext(container)
        context.autosaveEnabled = false
    }
    private func optionalFind(_ id: UUID) throws -> TrackedItem? {
        var descriptor = FetchDescriptor(predicate: TrackedItem.predicate(id: id))
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
    private func find(_ id: UUID) throws -> TrackedItem {
        guard let item = try optionalFind(id) else { throw Failure.missingItem }
        return item
    }
    private func active(_ id: UUID) throws -> TrackedItem {
        let item = try find(id)
        guard item.status == .active else { throw Failure.invalidState }
        return item
    }
    private func validate(_ item: TrackedItem) throws {
        guard !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              item.estimatedPrice.isFinite, item.estimatedPrice >= 0,
              item.createdAt.timeIntervalSinceReferenceDate.isFinite,
              item.expiryDate.timeIntervalSinceReferenceDate.isFinite,
              item.cycleDays >= 0,
              ItemCategory(rawValue: item.categoryRaw) != nil,
              item.lifeBarTypeRaw.isEmpty || LifeBarType(rawValue: item.lifeBarTypeRaw) != nil,
              ItemStatus(rawValue: item.statusRaw) != nil,
              item.isFrozen == (item.frozenAt != nil),
              item.frozenAt.map({ $0 >= item.createdAt && $0.timeIntervalSinceReferenceDate.isFinite }) ?? true,
              (item.status == .active) == (item.resolvedAt == nil),
              item.status == .active || !item.isFrozen,
              item.resolvedAt.map({ $0.timeIntervalSinceReferenceDate.isFinite && $0 >= item.createdAt }) ?? true
        else { throw Failure.invalidInput }
        if item.lifecycleData == nil {
            guard item.expiryDate > item.createdAt, item.cycleDays > 0 else { throw Failure.invalidInput }
        }
        let record = try item.lifecycleRecord()
        if item.lifecycleData != nil {
            guard item.lifeBarTypeRaw == (record.kind?.rawValue ?? "") else { throw Failure.invalidInput }
        }
        try LifecycleValidation.validate(record)
    }
    private func deduplicateImage(_ item: TrackedItem) throws {
        if let bytes = item.photoData {
            let key = ItemImageAsset.key(for: bytes)
            var descriptor = FetchDescriptor<ItemImageAsset>(predicate: #Predicate { $0.id == key })
            descriptor.fetchLimit = 1
            if try context.fetch(descriptor).isEmpty { context.insert(ItemImageAsset(bytes: bytes)) }
            item.imageAssetID = key
            item.photoData = nil
        }
        if let key = item.imageAssetID {
            guard try context.fetchCount(FetchDescriptor<ItemImageAsset>(predicate: #Predicate { $0.id == key })) > 0 else {
                throw Failure.invalidInput
            }
        }
    }
    private func nextSequence() throws -> Int {
        var descriptor = FetchDescriptor<OperationLog>(sortBy: [SortDescriptor(\.sequence, order: .reverse)])
        descriptor.fetchLimit = 1
        let current = try context.fetch(descriptor).first?.sequence ?? 0
        guard current < Int.max else { throw Failure.invalidState }
        return current + 1
    }
    private func readAll() throws -> [ItemSnapshot] {
        try context.fetch(FetchDescriptor<TrackedItem>(sortBy: [SortDescriptor(\.name)])).map(ItemSnapshot.init)
    }
    func hasApplied(_ id: UUID) throws -> Bool {
        let receiptContext = ModelContext(container)
        let lookup: UUID? = id
        return try receiptContext.fetchCount(FetchDescriptor<OperationLog>(predicate: #Predicate { $0.requestID == lookup })) > 0
    }
    @discardableResult
    func execute(_ command: Command, at now: Date = .now) throws -> [ItemSnapshot] {
        try executeBatch([command], at: now)
    }
    /// Validate/commit all changes and one durable Undo record in one save; failure rolls everything back.
    @discardableResult
    func executeBatch(_ commands: [Command], at now: Date = .now, requestID: UUID? = nil) throws -> [ItemSnapshot] {
        refresh()
        do {
            guard now.timeIntervalSinceReferenceDate.isFinite else { throw Failure.invalidInput }
            if let requestID, try hasApplied(requestID) { throw Failure.duplicateRequest }
            var before: [UUID: ItemSnapshot] = [:]
            var touched = Set<UUID>()
            var events: [(UUID, LifecycleEvent)] = []
            var purchaseCommands: [[String: Any]] = []
            func remember(_ item: TrackedItem) {
                if touched.insert(item.id).inserted { before[item.id] = ItemSnapshot(item) }
            }
            func event(_ id: UUID, _ kind: LifecycleEventKind, _ detail: String? = nil,
                       storage: StorageState? = nil, related: UUID? = nil, quantity: Sourced<ValueRange>? = nil,
                       usage: Sourced<Double>? = nil, unit: String? = nil, duration: Double? = nil, initial: Sourced<Double>? = nil) {
                events.append((id, LifecycleEvent(at: now, kind: kind, detail: detail, relatedItemID: related,
                    storage: storage, quantity: quantity, usageDelta: usage, unit: unit, observedDurationDays: duration, initialQuantity: initial)))
            }
            for command in commands {
                switch command {
                case .query: continue // Read-only: no log, sequence, or Undo slot.
                case .recordPurchase(let snapshot):
                    let record = try snapshot.makeItem().lifecycleRecord()
                    purchaseCommands.append(["kind": "PURCHASE", "sourceKind": "voice", "product": ["name": snapshot.name,
                        "brand": record.product.brand.map { $0 as Any } ?? NSNull(),
                        "size": record.product.size.map { $0 as Any } ?? NSNull(),
                        "location": record.storage.location.map { $0 as Any } ?? NSNull(),
                        "quantity": NSNull(), "unit": NSNull()]])
                case .add(let snapshot):
                    guard try optionalFind(snapshot.id) == nil, !touched.contains(snapshot.id), snapshot.statusRaw == "active" else { throw Failure.invalidInput }
                    let item = snapshot.makeItem()
                    touched.insert(item.id)
                    context.insert(item)
                case .update(let snapshot):
                    let item = try active(snapshot.id)
                    guard snapshot.statusRaw == "active", snapshot.createdAt == item.createdAt else { throw Failure.invalidState }
                    guard try snapshot.makeItem().lifecycleRecord().revision == item.lifecycleRecord().revision else { throw Failure.undoConflict }
                    let proposed = snapshot.makeItem()
                    try validate(proposed)
                    remember(item)
                    snapshot.apply(to: item)
                    event(item.id, .corrected)
                case .complete(let id, let happenedAt, let outcome):
                    let item = try active(id)
                    guard happenedAt.map({ $0 <= now && $0 >= .distantPast }) ?? true else { throw Failure.invalidInput }
                    remember(item)
                    var record = try item.lifecycleRecord()
                    record.completion = CompletionObservation(recordedAt: now, happenedAt: happenedAt.map {
                        Sourced(value: $0, evidence: Evidence(source: .user, verification: .verified, userConfirmed: true))
                    }, outcome: outcome)
                    item.status = .consumed
                    item.resolvedAt = now // Time recorded; actual completion may remain unknown.
                    item.isFrozen = false; item.frozenAt = nil
                    try item.setLifecycleRecord(record)
                    event(id, .completed, happenedAt == nil ? "Completion date unknown" : nil)
                case .seen(let id):
                    let item = try active(id)
                    remember(item)
                    var record = try item.lifecycleRecord()
                    record.lastSeenAt = Sourced(value: now, evidence: Evidence(source: .user, verification: .verified, userConfirmed: true))
                    try item.setLifecycleRecord(record)
                    event(id, .confirmedPresent)
                case .openOn(let id, let opened):
                    let item = try active(id)
                    guard opened <= now, opened >= .distantPast else { throw Failure.invalidInput }
                    var record = try item.lifecycleRecord()
                    guard !item.isFrozen, record.storage.condition != .frozen else { throw Failure.invalidState }
                    remember(item)
                    record.openingState = .opened
                    record.openedAt = Sourced(value: opened, evidence: Evidence(source: .user, verification: .verified, userConfirmed: true))
                    item.isUnopened = false
                    try item.setLifecycleRecord(record)
                    event(id, .opened, "Opening date supplied or corrected")
                case .consume(let id), .discard(let id):
                    let item = try active(id)
                    guard now >= item.createdAt else { throw Failure.invalidInput }
                    remember(item)
                    var record = try item.lifecycleRecord()
                    if case .consume = command {
                        item.status = .consumed
                        if record.kind == .consumption, let start = record.consumption.periodStartedAt, now > start {
                            let duration = now.timeIntervalSince(start) / 86_400
                            record.consumption.completedPeriods.append(ConsumptionPeriod(durationDays: duration,
                                initialQuantity: record.consumption.initial?.value, unit: record.consumption.unit))
                            record.consumption.completedPeriods = Array(record.consumption.completedPeriods.suffix(30))
                            event(id, .consumed, unit: record.consumption.unit, duration: duration, initial: record.consumption.initial)
                        } else { event(id, .consumed) }
                    } else { item.status = .discarded; event(id, .discarded) }
                    item.resolvedAt = now
                    item.isFrozen = false
                    item.frozenAt = nil
                    try item.setLifecycleRecord(record)
                case .reset(let id):
                    let item = try find(id)
                    var record = try item.lifecycleRecord()
                    guard record.primaryType == .cycle || record.kind == nil || record.kind == .usage, now >= item.createdAt else { throw Failure.invalidState }
                    remember(item)
                    record.kind = .cycle
                    var dates = record.recurrence.completionDates ?? []
                    if let previous = record.recurrence.lastCompleted?.value, !dates.contains(previous) { dates.append(previous) }
                    if !dates.contains(now) { dates.append(now) }
                    record.recurrence.completionDates = Array(dates.sorted().suffix(12))
                    record.recurrence.reminder = nil
                    record.completion = nil
                    record.recurrence.lastCompleted = Sourced(value: now, evidence: Evidence(source: .user, verification: .verified, userConfirmed: true))
                    var calendar = Calendar(identifier: .gregorian)
                    if let zone = record.recurrence.timeZoneID.flatMap(TimeZone.init(identifier:)) { calendar.timeZone = zone }
                    if let days = record.recurrence.intervalDays?.value {
                        guard let next = calendar.date(byAdding: .day, value: days, to: now) else { throw Failure.invalidInput }
                        item.expiryDate = next // Legacy compatibility projection only.
                    }
                    item.status = .active; item.resolvedAt = nil
                    item.isFrozen = false; item.frozenAt = nil
                    try item.setLifecycleRecord(record)
                    event(id, .cycleCompleted)
                case .partialConsume(let id, let amount):
                    let item = try active(id)
                    var record = try item.lifecycleRecord()
                    guard record.kind == .consumption || record.kind == nil, amount.isFinite, amount > 0 else { throw Failure.invalidInput }
                    remember(item)
                    record.kind = .consumption
                    if let current = record.consumption.remaining {
                        guard current.value.upper >= amount else { throw Failure.invalidInput }
                        let observedNow = record.consumption.lastCalibration == now
                        // Other use may have gone unrecorded. A stale observation supplies only an upper bound.
                        let lower = observedNow ? max(0, current.value.lower - amount) : 0
                        record.consumption.remaining = Sourced(value: ValueRange(lower: lower, upper: current.value.upper - amount),
                            evidence: Evidence(source: .user, verification: .estimated))
                    }
                    record.consumption.measured = nil
                    record.consumption.lastCalibration = now
                    try item.setLifecycleRecord(record)
                    event(id, .partiallyConsumed, quantity: Sourced(value: ValueRange(lower: amount, upper: amount),
                        evidence: Evidence(source: .user, verification: .verified, userConfirmed: true)), unit: record.consumption.unit)
                case .adjustQuantity(let id, let quantity), .calibrate(let id, let quantity):
                    let item = try active(id)
                    var record = try item.lifecycleRecord()
                    guard record.kind == .consumption || record.kind == nil, quantity.value.isValid else { throw Failure.invalidInput }
                    remember(item)
                    record.kind = .consumption
                    if !record.product.safetySensitive, let rate = ConsumptionLearning.calibratedRate(previous: record.consumption.remaining,
                        previousDate: record.consumption.lastCalibration, current: quantity, now: now) {
                        record.consumption.ratePerDay = rate
                    }
                    record.consumption.remaining = quantity
                    record.consumption.measured = quantity.evidence.permitsVerified && quantity.value.lower == quantity.value.upper ?
                        Sourced(value: quantity.value.lower, evidence: quantity.evidence) : nil
                    record.consumption.lastCalibration = now
                    record.consumption.calibrations.append(Calibration(at: now, quantity: quantity))
                    record.consumption.calibrations = Array(record.consumption.calibrations.suffix(20))
                    try item.setLifecycleRecord(record)
                    let eventKind: LifecycleEventKind
                    if case .adjustQuantity = command { eventKind = .quantityAdjusted } else { eventKind = .calibrated }
                    event(id, eventKind, quantity: quantity, unit: record.consumption.unit)
                case .replenish(let id, let initial):
                    let item = try find(id)
                    var record = try item.lifecycleRecord()
                    guard record.kind == .consumption || record.kind == nil else { throw Failure.invalidState }
                    remember(item)
                    record.kind = .consumption
                    record.consumption.initial = initial ?? record.consumption.initial
                    record.consumption.remaining = record.consumption.initial.map {
                        Sourced(value: ValueRange(lower: $0.value, upper: $0.value), evidence: $0.evidence)
                    }
                    record.consumption.measured = nil
                    record.consumption.lastCalibration = now
                    record.consumption.periodStartedAt = now
                    let normalized = ConsumptionLearning.comparableDurations(data: record.consumption)
                    if !record.product.safetySensitive {
                        record.consumption.ratePerDay = ConsumptionLearning.rate(initial: record.consumption.initial?.value, periods: normalized) ?? record.consumption.ratePerDay
                    }
                    item.status = .active; item.resolvedAt = nil
                    try item.setLifecycleRecord(record)
                    event(id, .replenished, quantity: record.consumption.remaining, unit: record.consumption.unit)
                case .accumulateUsage(let id, let delta):
                    let item = try active(id)
                    var record = try item.lifecycleRecord()
                    guard record.kind == .usage || record.kind == nil, delta.isFinite, delta > 0 else { throw Failure.invalidInput }
                    remember(item)
                    record.kind = .usage
                    let totalIsVerified = record.usage.baselineKnown && record.usage.accumulated?.evidence.permitsVerified == true
                    record.usage.accumulated = Sourced(value: (record.usage.accumulated?.value ?? 0) + delta,
                        evidence: Evidence(source: .user, verification: totalIsVerified ? .verified : .estimated, userConfirmed: totalIsVerified))
                    try item.setLifecycleRecord(record)
                    event(id, .usageAdded, usage: Sourced(value: delta, evidence: Evidence(source: .user,
                        verification: .verified, userConfirmed: true)), unit: record.usage.unit)
                case .open(let id):
                    let item = try active(id)
                    var record = try item.lifecycleRecord()
                    guard !item.isFrozen, record.storage.condition != .frozen else { throw Failure.invalidState }
                    guard record.openedAt == nil else { throw Failure.invalidState }
                    remember(item)
                    record.openingState = .opened
                    record.openedAt = Sourced(value: now, evidence: Evidence(source: .user, verification: .verified, userConfirmed: true))
                    item.isUnopened = false
                    // No generic opened duration becomes an actual expiry. Printed labels remain intact.
                    try item.setLifecycleRecord(record)
                    event(id, .opened)
                case .storage(let id, let state):
                    let item = try active(id)
                    var record = try item.lifecycleRecord()
                    remember(item)
                    let previouslyFrozen = item.isFrozen
                    record.storage = state
                    item.isFrozen = state.condition == .frozen
                    item.frozenAt = item.isFrozen ? (item.frozenAt ?? now) : nil
                    try item.setLifecycleRecord(record)
                    event(id, item.isFrozen ? .frozen : (previouslyFrozen ? .thawed : .storageChanged), storage: state)
                case .freeze(let id, let frozen):
                    let item = try active(id)
                    var record = try item.lifecycleRecord()
                    guard record.kind == .expiry || record.kind == .consumption || record.kind == nil else { throw Failure.invalidState }
                    guard item.isFrozen != frozen else { continue }
                    guard now >= item.createdAt, item.frozenAt.map({ now >= $0 }) ?? true else { throw Failure.invalidInput }
                    remember(item)
                    item.isFrozen = frozen; item.frozenAt = frozen ? now : nil
                    record.storage.condition = frozen ? .frozen : .unknown
                    record.storage.evidence = Evidence(source: .user, verification: .verified, userConfirmed: true)
                    try item.setLifecycleRecord(record)
                    event(id, frozen ? .frozen : .thawed, storage: record.storage)
                case .category(let id, let category, let custom):
                    let item = try active(id)
                    var record = try item.lifecycleRecord()
                    remember(item)
                    item.category = category
                    record.product.customCategory = category == .custom ? custom : nil
                    record.product.categoryEvidence = Evidence(source: .user, verification: .verified, userConfirmed: true)
                    try item.setLifecycleRecord(record)
                    event(id, .corrected, "Category")
                case .resetPrediction(let id):
                    let item = try active(id)
                    var record = try item.lifecycleRecord()
                    remember(item)
                    record.consumption.habitEpoch = UUID()
                    record.consumption.completedPeriods = []
                    record.consumption.ratePerDay = nil
                    try item.setLifecycleRecord(record)
                    event(id, .predictionReset)
                case .merge(let targetID, let sourceID, let confirmed):
                    guard confirmed else { throw Failure.confirmationRequired }
                    guard targetID != sourceID else { throw Failure.invalidInput }
                    let target = try active(targetID), source = try active(sourceID)
                    var a = try target.lifecycleRecord()
                    let b = try source.lifecycleRecord()
                    guard a.kind == .consumption, b.kind == .consumption,
                          a.consumption.unit != nil, a.consumption.unit == b.consumption.unit,
                          a.dates == b.dates, a.storage == b.storage,
                          a.product.productIdentifier == b.product.productIdentifier,
                          let ar = a.consumption.remaining, let br = b.consumption.remaining,
                          let ai = a.consumption.initial, let bi = b.consumption.initial else { throw Failure.invalidInput }
                    remember(target); remember(source)
                    a.consumption.initial = Sourced(value: ai.value + bi.value, evidence: Evidence(source: .user, verification: .estimated))
                    a.consumption.remaining = Sourced(value: ValueRange(lower: ar.value.lower + br.value.lower, upper: ar.value.upper + br.value.upper), evidence: Evidence(source: .user, verification: .estimated))
                    a.consumption.measured = nil; a.consumption.ratePerDay = nil
                    a.consumption.lastCalibration = now
                    try target.setLifecycleRecord(a)
                    context.delete(source)
                    event(targetID, .merged, related: sourceID)
                }
            }
            guard !touched.isEmpty || !purchaseCommands.isEmpty else { return try readAll() }
            var changes: [ItemChange] = []
            for id in touched.sorted(by: { $0.uuidString < $1.uuidString }) {
                let item = try optionalFind(id)
                if let item {
                    if let previous = before[id] {
                        let prior = try previous.makeItem().lifecycleRecord()
                        guard prior.updatedAt.map({ now >= $0 }) ?? true, prior.revision < Int.max else { throw Failure.invalidInput }
                        var record = try item.lifecycleRecord()
                        record.revision = prior.revision + 1
                        record.updatedAt = now
                        try item.setLifecycleRecord(record)
                    }
                    try validate(item); try deduplicateImage(item)
                }
                var original = before[id]
                if let bytes = original?.photoData {
                    let key = ItemImageAsset.key(for: bytes)
                    if try context.fetchCount(FetchDescriptor<ItemImageAsset>(predicate: #Predicate { $0.id == key })) == 0 {
                        context.insert(ItemImageAsset(bytes: bytes))
                    }
                    original?.photoData = nil; original?.imageAssetID = key
                }
                changes.append(ItemChange(id: id, before: original, after: item.map(ItemSnapshot.init)))
            }
            let log: OperationLog
            if !purchaseCommands.isEmpty {
                // Legacy quick-update purchases use the same history-only reducer and ONE save as lifecycle changes.
                let runtime = try HouseholdVoiceRuntime()
                let workspace = try householdWorkspace()
                let workspaceBefore = workspace?.payload
                let state = try workspaceBefore.map(HouseholdVoiceRuntime.object) ?? runtime.call("empty", arguments: [])
                let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                let output = try runtime.call("execute", arguments: [state, purchaseCommands,
                    (requestID ?? UUID()).uuidString.lowercased(), iso.string(from: now)])
                guard output["status"] as? String == "applied", var after = output["state"] as? [String: Any] else { throw Failure.invalidInput }
                after["inventory"] = []
                let workspaceAfter = try HouseholdVoiceRuntime.data(after)
                if let workspace { workspace.payload = workspaceAfter } else { context.insert(HouseholdWorkspace(payload: workspaceAfter)) }
                let batch = HouseholdBatchRecord(changes: changes, workspaceBefore: workspaceBefore, workspaceAfter: workspaceAfter)
                log = OperationLog(kind: "HouseholdV1", itemID: nil, timestamp: now, before: nil,
                    after: try JSONEncoder().encode(batch), sequence: try nextSequence())
            } else {
                let batch = OperationBatch(changes: changes)
                log = OperationLog(kind: "BatchV2", itemID: nil, timestamp: now, before: nil,
                    after: try JSONEncoder().encode(batch), sequence: try nextSequence())
            }
            log.requestID = requestID
            context.insert(log)
            for (id, value) in events {
                let start = changes.first(where: { $0.id == id }).flatMap { $0.before ?? $0.after }?.createdAt
                guard start.map({ now >= $0 }) ?? true else { throw Failure.invalidInput }
                context.insert(try LifecycleHistoryEvent(itemID: id, operationID: log.id, event: value))
            }
            let result = try readAll()
            try context.save()
            return result
        } catch { context.rollback(); throw error }
    }

    @discardableResult
    func undo() throws -> Bool {
        refresh()
        do {
            var descriptor = FetchDescriptor<OperationLog>(predicate: #Predicate { !$0.undone && $0.kind != "Query" },
                sortBy: [SortDescriptor(\.sequence, order: .reverse)])
            descriptor.fetchLimit = 1
            guard let log = try context.fetch(descriptor).first else { return false }
            if log.kind == "HouseholdV1" { return try undoHousehold(log) }
            let changes: [ItemChange]
            if log.kind == "BatchV2", let data = log.after {
                let batch = try JSONDecoder().decode(OperationBatch.self, from: data)
                guard batch.version == 2 else { throw Failure.invalidInput }
                changes = batch.changes
            } else if let id = log.itemID, let after = log.after {
                changes = [ItemChange(id: id, before: try log.before.map { try JSONDecoder().decode(ItemSnapshot.self, from: $0) },
                    after: try JSONDecoder().decode(ItemSnapshot.self, from: after))]
            } else { throw Failure.invalidInput }
            guard !changes.isEmpty, Set(changes.map(\.id)).count == changes.count,
                  changes.allSatisfy({ change in (change.before?.id ?? change.id) == change.id && (change.after?.id ?? change.id) == change.id })
            else { throw Failure.invalidInput }
            // Check the ENTIRE batch before restoring anything.
            for change in changes {
                let current = try optionalFind(change.id).map(ItemSnapshot.init)
                guard equivalent(current, change.after) else { throw Failure.undoConflict }
            }
            for change in changes {
                if let before = change.before {
                    if let item = try optionalFind(change.id) { before.apply(to: item) }
                    else { context.insert(before.makeItem()) }
                } else if let item = try optionalFind(change.id) { context.delete(item) }
            }
            let operationID = log.id
            let events = try context.fetch(FetchDescriptor<LifecycleHistoryEvent>(predicate: #Predicate { $0.operationID == operationID }))
            for event in events { event.reversed = true }
            log.undone = true
            try context.save()
            return true
        } catch { context.rollback(); throw error }
    }
    private func equivalent(_ lhs: ItemSnapshot?, _ rhs: ItemSnapshot?) -> Bool {
        guard var lhs, var rhs else { return lhs == rhs }
        // Additive migration is not a user edit. Old log bytes remain readable.
        if rhs.lifecycleData == nil, lhs.lifecycleData != nil {
            do {
                var old = try rhs.makeItem().lifecycleRecord()
                if rhs.isFrozen {
                    old.storage.condition = .frozen
                    old.storage.evidence = Evidence(source: .legacy, verification: .needsConfirmation)
                }
                if try lhs.makeItem().lifecycleRecord() == old { lhs.lifecycleData = nil }
            } catch { return false }
        }
        if let bytes = rhs.photoData, lhs.imageAssetID == ItemImageAsset.key(for: bytes) {
            lhs.photoData = bytes; lhs.imageAssetID = nil; rhs.imageAssetID = nil
        }
        return lhs == rhs
    }
    private func householdWorkspace() throws -> HouseholdWorkspace? {
        let rows = try context.fetch(FetchDescriptor<HouseholdWorkspace>())
        guard rows.count <= 1 else { throw Failure.invalidState }
        return rows.first
    }
    /// Accepted utterance -> pure rules -> validated snapshots -> a SINGLE SwiftData save.
    /// Low-risk supported actions execute immediately; ambiguity/failure returns without writes.
    func executeHousehold(text: String, requestID: UUID, at now: Date = .now, plan: [String: Any]? = nil, planContext: [String: Any]? = nil, expectedState: Data? = nil, commands: [[String: Any]]? = nil, expectedRevision: Int? = nil) throws -> String {
        if try hasApplied(requestID) { return "Already saved. No duplicate purchase was created." }
        if text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: ".", with: "") == "undo" {
            return try undo() ? "Undone." : "Nothing to undo."
        }
        refresh()
        do {
            let runtime = try HouseholdVoiceRuntime()
            let workspace = try householdWorkspace()
            let workspaceBefore = workspace?.payload
            var state = try workspaceBefore.map(HouseholdVoiceRuntime.object) ?? runtime.call("empty", arguments: [])
            if let expectedRevision, (state["revision"] as? Int ?? 0) != expectedRevision { throw Failure.undoConflict }
            let inventory = try readAll()
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let projections = try householdProjections(inventory)
            state["inventory"] = projections
            if let expectedState, try HouseholdVoiceRuntime.data(state) != expectedState { throw Failure.undoConflict }
            let output: [String: Any]
            if let commands {
                output = try runtime.call("execute", arguments: [state, commands, requestID.uuidString.lowercased(), iso.string(from: now)])
            } else if let plan, let planContext {
                output = try runtime.call("handlePlan", arguments: [state, plan, planContext, requestID.uuidString.lowercased(), iso.string(from: now)], namespace: "VoicePlanV2")
            } else {
                output = try runtime.call("handle", arguments: [state, text, requestID.uuidString.lowercased(), iso.string(from: now)])
            }
            guard let status = output["status"] as? String, let message = output["message"] as? String else { throw Failure.invalidInput }
            if let commands = output["commands"] as? [[String: Any]], commands.count == 1, commands.first?["kind"] as? String == "UNDO" {
                return try undo() ? "Undone." : "Nothing to undo."
            }
            guard status == "applied" else { return message }
            guard var afterState = output["state"] as? [String: Any],
                  let afterInventory = afterState["inventory"] as? [[String: Any]], afterInventory.count <= 100_000 else { throw Failure.invalidInput }
            var changes: [ItemChange] = []
            var remap: [String: String] = [:]
            let beforeMap = Dictionary(uniqueKeysWithValues: inventory.map { ($0.id.uuidString.lowercased(), $0) })
            let projectedMap = Dictionary(uniqueKeysWithValues: projections.compactMap { value -> (String, [String: Any])? in
                guard let id = value["id"] as? String else { return nil }; return (id, value)
            })
            var seen = Set<String>()
            for var value in afterInventory {
                guard let key = value["id"] as? String, seen.insert(key).inserted,
                      let name = value["name"] as? String, !name.isEmpty, name.count <= 200 else { throw Failure.invalidInput }
                if let number = value["quantity"] as? NSNumber { guard number.doubleValue.isFinite, number.doubleValue >= 0 else { throw Failure.invalidInput } }
                if let before = projectedMap[key], try HouseholdVoiceRuntime.data(before) == HouseholdVoiceRuntime.data(value) { continue }
                let previous = beforeMap[key]
                let id = previous?.id ?? HouseholdVoiceRuntime.stableID(key)
                remap[key] = id.uuidString.lowercased(); value["id"] = id.uuidString.lowercased()
                let item: TrackedItem
                if let previous { item = try find(previous.id) }
                else { item = TrackedItem(id: id, name: name, createdAt: now); context.insert(item) }
                item.name = name
                item.householdData = try HouseholdVoiceRuntime.data(value)
                var record = try item.lifecycleRecord()
                if value["brand"] != nil { record.product.brand = value["brand"] as? String }
                if value["size"] != nil { record.product.size = value["size"] as? String }
                if value["location"] != nil { record.storage.location = value["location"] as? String }
                if let opened = value["openedAt"] as? String, let date = iso.date(from: opened) {
                    guard date <= now else { throw Failure.invalidInput }
                    record.openingState = .opened
                    record.openedAt = Sourced(value: date, evidence: Evidence(source: .user, verification: .verified, userConfirmed: true))
                    item.isUnopened = false
                }
                let oldDay = projectedMap[key]?["date"] as? String
                if let day = value["date"] as? String, day != oldDay {
                    let parts = day.split(separator: "-").compactMap { Int($0) }
                    guard parts.count == 3 else { throw Failure.invalidInput }
                    let civil = CivilDate(year: parts[0], month: parts[1], day: parts[2], timeZoneID: TimeZone.current.identifier)
                    guard civil.start() != nil else { throw Failure.invalidInput }
                    let label = DateLabel(rawValue: value["label"] as? String ?? "") ?? .expiration
                    record.kind = .expiry
                    record.dates.append(LifecycleDate(label: label, dateOnly: civil,
                        evidence: Evidence(source: .user, verification: .verified, observedText: value["dateEvidence"] as? String, userConfirmed: true)))
                } else if oldDay != nil, value["date"] == nil {
                    record.dates.removeAll { $0.evidence.verification == .estimated }
                }
                if let status = value["status"] as? String, status != item.statusRaw {
                    guard ["active", "consumed", "discarded"].contains(status) else { throw Failure.invalidInput }
                    item.statusRaw = status
                    item.resolvedAt = status == "active" ? nil : now
                    if status != "active" { item.isFrozen = false; item.frozenAt = nil }
                }
                guard record.revision < Int.max else { throw Failure.invalidInput }
                record.revision += 1; record.updatedAt = now
                try item.setLifecycleRecord(record)
                try validate(item)
                changes.append(ItemChange(id: id, before: previous, after: ItemSnapshot(item)))
            }
            // No reducer action may silently delete an existing inventory record.
            guard Set(beforeMap.keys).isSubset(of: seen) else { throw Failure.invalidInput }
            func replaceIDs(_ value: Any) -> Any {
                if let text = value as? String { return remap[text] ?? text }
                if let array = value as? [Any] { return array.map(replaceIDs) }
                if let object = value as? [String: Any] { return object.mapValues(replaceIDs) }
                return value
            }
            afterState = replaceIDs(afterState) as? [String: Any] ?? afterState
            afterState["inventory"] = [] // canonical inventory is always read from TrackedItem, never a parallel store
            let workspaceAfter = try HouseholdVoiceRuntime.data(afterState)
            if let workspace { workspace.payload = workspaceAfter }
            else { context.insert(HouseholdWorkspace(payload: workspaceAfter)) }
            let batch = HouseholdBatchRecord(changes: changes, workspaceBefore: workspaceBefore, workspaceAfter: workspaceAfter)
            let log = OperationLog(kind: "HouseholdV1", itemID: nil, timestamp: now, before: nil,
                after: try JSONEncoder().encode(batch), sequence: try nextSequence())
            log.requestID = requestID
            context.insert(log)
            try context.save()
            return message
        } catch { context.rollback(); throw error }
    }
    private func householdProjections(_ inventory: [ItemSnapshot]) throws -> [[String: Any]] {
        return try inventory.map { snapshot in
                var value = try snapshot.householdData.map(HouseholdVoiceRuntime.object) ?? [:]
                value["id"] = snapshot.id.uuidString.lowercased()
                value["name"] = snapshot.name
                value["status"] = snapshot.statusRaw
                let record = try snapshot.makeItem().lifecycleRecord()
                if value["brand"] == nil { value["brand"] = record.product.brand.map { $0 as Any } ?? NSNull() }
                if value["size"] == nil { value["size"] = record.product.size.map { $0 as Any } ?? NSNull() }
                if value["location"] == nil { value["location"] = record.storage.location.map { $0 as Any } ?? NSNull() }
                for key in ["quantity", "unit"] where value[key] == nil { value[key] = NSNull() }
                if value["stock"] == nil { value["stock"] = "unknown" }
                value["recordRevision"] = record.revision
                if value["date"] == nil, let date = record.dates.last, let day = date.dateOnly {
                    value["date"] = String(format: "%04d-%02d-%02d", day.year, day.month, day.day)
                    value["label"] = date.label.rawValue
                    value["dateSource"] = date.evidence.verification == .estimated ? "estimated" : "recorded"
                }
                return value
            }
    }
    func householdState() throws -> [String: Any] {
        refresh()
        var state = try householdWorkspace().map { try HouseholdVoiceRuntime.object($0.payload) } ?? HouseholdVoiceRuntime().call("empty", arguments: [])
        state["inventory"] = try householdProjections(readAll())
        return state
    }
    func householdReport(_ method: String, arguments: [Any]) throws -> [String: Any] {
        guard ["purchaseSummary", "transactionCandidates", "priceComparisons", "duplicatePurchases", "exportList", "suggestions", "sharedList"].contains(method) else { throw Failure.invalidInput }
        return try HouseholdVoiceRuntime().call(method, arguments: [householdState()] + arguments)
    }
    func executeHouseholdLLM(text: String, eventID: UUID, planningID: UUID, client: VoiceLLMClient, at now: Date = .now, observedPlan: (([String: Any]) -> Void)? = nil) async throws -> String {
        if try hasApplied(eventID) { return "Already saved. No duplicate purchase was created." }
        refresh()
        let runtime = try HouseholdVoiceRuntime()
        var state = try householdWorkspace().map { try HouseholdVoiceRuntime.object($0.payload) } ?? runtime.call("empty", arguments: [])
        state["inventory"] = try householdProjections(readAll())
        let before = try HouseholdVoiceRuntime.data(state)
        let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let minimized = try runtime.call("buildContext", arguments: [state, text, planningID.uuidString.lowercased(), iso.string(from: now), TimeZone.current.identifier, Locale.current.identifier.replacingOccurrences(of: "_", with: "-")], namespace: "VoicePlanV2")
        let body = try HouseholdVoiceRuntime.data(minimized)
        let response = try await client.plan(body: body)
        try Task.checkCancellation()
        let envelope = try HouseholdVoiceRuntime.object(response)
        guard let plan = envelope["plan"] as? [String: Any] else { throw Failure.invalidInput }
        // Re-read canonical records and revalidate revisions after the network await, before any write.
        let message = try executeHousehold(text: text, requestID: eventID, at: now, plan: plan, planContext: minimized, expectedState: before)
        observedPlan?(plan)
        return message
    }
    private func undoHousehold(_ log: OperationLog) throws -> Bool {
        guard let data = log.after else { throw Failure.invalidInput }
        let batch = try JSONDecoder().decode(HouseholdBatchRecord.self, from: data)
        guard batch.version == 1, Set(batch.changes.map(\.id)).count == batch.changes.count,
              batch.changes.allSatisfy({ ($0.before?.id ?? $0.id) == $0.id && ($0.after?.id ?? $0.id) == $0.id }),
              let workspace = try householdWorkspace(), workspace.payload == batch.workspaceAfter else { throw Failure.undoConflict }
        for change in batch.changes {
            guard equivalent(try optionalFind(change.id).map(ItemSnapshot.init), change.after) else { throw Failure.undoConflict }
        }
        for change in batch.changes {
            if let before = change.before {
                guard let item = try optionalFind(change.id) else { throw Failure.undoConflict }
                before.apply(to: item)
            } else if let item = try optionalFind(change.id) { context.delete(item) }
        }
        if let before = batch.workspaceBefore { workspace.payload = before }
        else { context.delete(workspace) }
        let operationID = log.id
        let events = try context.fetch(FetchDescriptor<LifecycleHistoryEvent>(predicate: #Predicate { $0.operationID == operationID }))
        for event in events { event.reversed = true }
        log.undone = true // receipt remains durable; replay does not become redo
        try context.save()
        return true
    }
    func setFrozen(_ frozen: Bool, id: UUID, at now: Date = .now) throws { try execute(.freeze(id, frozen), at: now) }
    func open(id: UUID, at now: Date = .now) throws { try execute(.open(id), at: now) }
}
