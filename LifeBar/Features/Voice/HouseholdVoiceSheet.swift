import SwiftUI
import SwiftData

/// Final transcripts produce native editable records through the existing deterministic writer.
@MainActor
struct HouseholdVoiceSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @State private var speech = SpeechController()
    @AppStorage("household.voiceDraft") private var text = ""
    @AppStorage("household.voiceEvent") private var event = ""
    @AppStorage("household.voiceSubmittedText") private var submittedText = ""
    @State private var response: String?
    @State private var saving = false
    @State private var succeededEvent: String?
    @State private var pending: Task<Void, Never>?
    @State private var results: [VoiceResultRow] = []
    @State private var editor: HouseholdEntryDraft?
    @State private var transactionEditor: RecordedTransactionDraft?
    @State private var tracking: VoiceTrackingEdit?
    let applied: @MainActor () -> Void
    private var operations: ItemOperations { ItemOperations(container: context.container) }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button(speech.isRecording ? "Stop and use transcript" : "Start speaking", systemImage: speech.isRecording ? "stop.circle" : "mic.fill") {
                        if speech.isRecording { speech.stop(); submit() }
                        else { Task { await speech.start { text = $0 } } }
                    }.disabled(saving)
                    TextEditor(text: $text).frame(minHeight: 80).accessibilityLabel("Edit your instruction").disabled(saving)
                    Button(response == nil ? "Use text" : "Try this instruction", action: submit)
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || saving || succeededEvent == event)
                    if let message = speech.message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                    if saving { ProgressView("Updating…"); Button("Cancel request") { pending?.cancel(); speech.stop() } }
                } header: { Text("What do you need?") } footer: {
                    Text("Speak or type. Clear everyday changes save directly; you can edit the result or undo.")
                }
                if let response { Section { Text(response).accessibilityAddTraits(.updatesFrequently) } }
                if !results.isEmpty {
                    Section("Your records") {
                        ForEach(results) { row in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(row.domainTitle).font(.caption).foregroundStyle(.secondary)
                                Button { edit(row) } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(row.name).font(.headline)
                                        if !row.detail.isEmpty { Text(row.detail).font(.subheadline).foregroundStyle(.secondary) }
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                }.buttonStyle(.plain).accessibilityHint("Edit this record")
                                if row.domain == "inventory" {
                                    Button("Edit LifeBar or dates") { editTracking(row) }.font(.subheadline)
                                }
                            }
                            .swipeActions { Button("Delete", role: .destructive) { remove(row) }; Button("Edit") { edit(row) } }
                        }
                    } footer: { Text("Tap a record to correct it. Purchases, current stock and LifeBars remain separate.") }
                }
                Section {
                    Button("Undo latest saved change", systemImage: "arrow.uturn.backward") {
                        do { response = try operations.undo() ? "Undone." : "Nothing to undo."; results = []; applied() }
                        catch { response = error.localizedDescription }
                    }.disabled(saving)
                    Button("Add or correct manually", systemImage: "square.and.pencil") {
                        do {
                            guard let list = ShoppingListProjection.read(try HouseholdVoiceRuntime.data(operations.householdState())) else { throw ItemOperations.Failure.invalidInput }
                            editor = HouseholdEntryDraft(list: list)
                        } catch { response = error.localizedDescription }
                    }.disabled(saving)
                }
            }
            .navigationTitle("Speak to LifeBar")
            .toolbar { Button("Done") { dismiss() }.disabled(saving) }
            .interactiveDismissDisabled(saving)
            .onAppear {
                do { if let id = UUID(uuidString: event), try operations.hasApplied(id) { succeededEvent = event; response = "Your previous update is already saved. Enter a new instruction to continue." } }
                catch { response = error.localizedDescription }
            }
            .onChange(of: text) { _, value in if !saving && value != submittedText { event = UUID().uuidString } }
            .onChange(of: speech.finalTranscript) { _, value in if let value, !value.isEmpty { text = value; submit() } }
            .onChange(of: scenePhase) { _, phase in if phase != .active { speech.stop() } }
            .onDisappear { speech.stop(); pending?.cancel() }
            .sheet(item: $editor) { draft in
                HouseholdEntryEditor(draft: draft) { updated in
                    response = try operations.executeHousehold(text: "", requestID: updated.id, commands: [updated.command()], expectedRevision: updated.revision)
                    reloadResults(); applied()
                }
            }
            .sheet(item: $transactionEditor) { draft in
                PurchaseTransactionEditor(draft: draft) { updated in
                    response = try operations.executeHousehold(text: "", requestID: updated.id, commands: [updated.command()], expectedRevision: updated.revision); reloadResults(); applied()
                }
            }
            .sheet(item: $tracking) { session in
                ManualItemEditor(draft: session.draft, isNew: false) { draft in
                    try MVPItemService(container: context.container).update(draft.snapshot()); reloadResults(); applied()
                }
            }
        }
    }
    private func submit() {
        guard !saving, succeededEvent != event, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        speech.stop(); saving = true
        let id = UUID(uuidString: event) ?? UUID(); event = id.uuidString; submittedText = text
        let input = text
        pending = Task {
            defer { saving = false }
            do {
                let before = try operations.householdState()
                var plan: [String: Any] = [:]
                response = try await operations.executeHouseholdLLM(text: input, eventID: id, planningID: UUID(), client: VoiceLLMClient.configured(), observedPlan: { plan = $0 })
                let after = try operations.householdState()
                let commands = plan["operations"] as? [[String: Any]] ?? []
                let referenced = Set(commands.flatMap { ($0["queryIDs"] as? [String] ?? []) + (($0["targetID"] as? String).map { [$0] } ?? []) })
                results = VoiceResultRow.read(after).filter { row in
                    referenced.contains(row.id) || !VoiceResultRow.read(before).contains(where: { $0.id == row.id && NSDictionary(dictionary: $0.data).isEqual(to: row.data) })
                }
                if try operations.hasApplied(id) { succeededEvent = id.uuidString }
                applied()
            } catch is CancellationError { response = "Request cancelled. Your instruction is kept. Retry or edit it when ready." }
            catch { response = error.localizedDescription + " Your instruction is kept. Retry, edit it, or enter manually." }
        }
    }
    private func reloadResults() {
        do { let ids = Set(results.map(\.id)); results = VoiceResultRow.read(try operations.householdState()).filter { ids.contains($0.id) } }
        catch { response = error.localizedDescription }
    }
    private func edit(_ row: VoiceResultRow) {
        do {
            let state = try operations.householdState()
            var selected = state; if let listID = row.data["listID"] as? String { selected["selectedListID"] = listID }
            guard let list = ShoppingListProjection.read(try HouseholdVoiceRuntime.data(selected)) else { throw ItemOperations.Failure.invalidInput }
            if row.domain == "transaction" {
                guard let current = (state["transactions"] as? [[String: Any]])?.first(where: { $0["id"] as? String == row.id }), let id = current["listID"] as? String, let revision = state["revision"] as? Int else { throw ItemOperations.Failure.invalidInput }
                transactionEditor = RecordedTransactionDraft(listID: id, revision: revision, record: current)
            } else if row.domain == "inventory" {
                guard let item = try operations.execute(.query).first(where: { $0.id.uuidString.lowercased() == row.id }) else { throw ItemOperations.Failure.invalidInput }
                editor = try HouseholdEntryDraft(inventory: item, list: list)
            } else {
                guard list.canEdit, let current = (row.domain == "purchase" ? list.purchases : list.rows + list.completed).first(where: { $0.id == row.id }) else { throw ItemOperations.Failure.invalidInput }
                editor = HouseholdEntryDraft(list: list, row: current, isPurchase: row.domain == "purchase")
            }
        } catch { response = error.localizedDescription }
    }
    private func editTracking(_ row: VoiceResultRow) {
        do {
            guard let item = try operations.execute(.query).first(where: { $0.id.uuidString.lowercased() == row.id }) else { throw ItemOperations.Failure.invalidInput }
            tracking = VoiceTrackingEdit(draft: try ManualItemDraft(item: item))
        } catch { response = error.localizedDescription }
    }
    private func remove(_ row: VoiceResultRow) {
        do {
            if row.domain == "transaction" {
                response = "Delete a purchase and its items from Purchases, where you can review the whole change first."; return
            }
            if row.domain == "inventory" { guard let id = UUID(uuidString: row.id) else { throw ItemOperations.Failure.invalidInput }; _ = try operations.execute(.discard(id)) }
            else { let state = try operations.householdState(); _ = try operations.executeHousehold(text: "", requestID: UUID(), commands: [["kind": "REMOVE", "targetID": row.id, "listID": row.data["listID"] ?? NSNull()]], expectedRevision: state["revision"] as? Int) }
            results.removeAll { $0.id == row.id }; response = "Removed. Undo is available."; applied()
        } catch { response = error.localizedDescription }
    }
}
private struct VoiceTrackingEdit: Identifiable { let id = UUID(); let draft: ManualItemDraft }
@MainActor
private struct VoiceResultRow: Identifiable {
    let id: String; let domain: String; let data: [String: Any]
    var name: String { data["name"] as? String ?? "Record" }
    var domainTitle: String { ["purchase", "transaction"].contains(domain) ? "Purchase history" : domain == "inventory" ? "Last recorded at home" : "Shopping list" }
    var detail: String {
        var parts = [String]()
        if let amount = data["quantity"] as? NSNumber { parts.append(amount.stringValue) }
        for key in ["unit", "brand", "size", "location", "purchasedAt", "date"] { if let value = data[key] as? String, !value.isEmpty { parts.append(value) } }
        if let amount = data["totalMinor"] as? NSNumber, let currency = data["currency"] as? String { parts.append(RecordedMoney.display(amount.int64Value, currency: currency)) }
        if domain == "inventory" { parts.append((data["confirmedAt"] as? String).map { "Last confirmed \($0)" } ?? "Current stock unconfirmed") }
        return parts.joined(separator: " · ")
    }
    static func read(_ state: [String: Any]) -> [VoiceResultRow] {
        var rows = [VoiceResultRow]()
        for (domain, values) in [("inventory", state["inventory"] as? [[String: Any]] ?? []), ("purchase", state["purchases"] as? [[String: Any]] ?? []), ("transaction", state["transactions"] as? [[String: Any]] ?? [])] {
            for x in values { if let id = x["id"] as? String { rows.append(VoiceResultRow(id: id, domain: domain, data: x)) } }
        }
        for list in state["lists"] as? [[String: Any]] ?? [] {
            for var x in list["items"] as? [[String: Any]] ?? [] { if let id = x["id"] as? String { x["listID"] = list["id"]; rows.append(VoiceResultRow(id: id, domain: "list", data: x)) } }
        }
        return rows
    }
}
