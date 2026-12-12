import SwiftUI
import SwiftData

/// One editable utterance, one review, one transaction and one Undo. No chat history or per-item forms.
@MainActor
struct QuickCommandSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage("mvp.commandDraft") private var text = ""
    @AppStorage("mvp.commandDraftID") private var requestID = ""
    @State private var speech = SpeechController()
    @State private var proposal: InputProposal?
    @State private var inventory: [ItemSnapshot] = []
    @State private var selection: [Int: Set<UUID>] = [:]
    @State private var error: String?
    @State private var saving = false
    let applied: @MainActor () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("Say or type a change") {
                    TextEditor(text: $text).disabled(saving).frame(minHeight: 110).accessibilityLabel("Editable command")
                    Button(speech.isRecording ? "Stop recording" : "Start dictation", systemImage: speech.isRecording ? "stop.circle" : "mic") {
                        if speech.isRecording { speech.stop() }
                        else { Task { await speech.start { text = $0 } } }
                    }
                    if let message = speech.message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                    Button("Review changes", action: review).disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || saving)
                }
                if let proposal {
                    Section("Changes to save") {
                        ForEach(proposal.intents.indices, id: \.self) { index in
                            let intent = proposal.intents[index]
                            if let item = intent.item { Label(intent.action == .purchase ? "Record purchase: \(item.name)" : "Add \(item.name)", systemImage: "plus.circle") }
                            else {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(intent.completionOutcome == .noLongerPresent ? "No longer present" : title(intent.action)).font(.headline)
                                    if let clarification = intent.clarification { Text(clarification).font(.footnote) }
                                    ForEach(intent.targetIDs, id: \.self) { id in
                                        Toggle(isOn: Binding(get: { selection[index, default: []].contains(id) }, set: { value in
                                            if value { selection[index, default: []].insert(id) } else { selection[index, default: []].remove(id) }
                                        })) {
                                            Text(inventory.first(where: { $0.id == id })?.name ?? "Saved item")
                                        }
                                    }
                                }
                            }
                        }
                        Button("Save changes", action: apply).disabled(!ready || saving)
                    } footer: { Text("One Undo reverses the whole change. Missing completion dates stay unknown.") }
                }
                if let error { Text(error).font(.footnote).foregroundStyle(.secondary) }
            }
            .navigationTitle("Quick update")
            .toolbar { Button("Done") { dismiss() } }
            .interactiveDismissDisabled(saving)
            .onAppear {
                do {
                    if let id = UUID(uuidString: requestID), try ItemOperations(container: context.container).hasApplied(id) {
                        text = ""; requestID = ""; error = "Your previous changes were already saved."
                    }
                } catch { self.error = error.localizedDescription }
            }
            .onChange(of: text) { _, _ in proposal = nil; error = nil }
            .onDisappear { speech.stop() }
        }
    }
    private var ready: Bool {
        guard let proposal else { return false }
        return proposal.intents.indices.allSatisfy { index in
            let intent = proposal.intents[index]
            if intent.action == .update { return selection[index, default: []].count == 1 }
            return intent.targetIDs.isEmpty || !selection[index, default: []].isEmpty
        }
    }
    private func review() {
        speech.stop()
        do {
            inventory = try ItemOperations(container: context.container).execute(.query)
            let id = UUID(uuidString: requestID) ?? UUID(); requestID = id.uuidString
            let value = try LocalCommandParser.proposal(text: text, inventory: inventory, requestID: id)
            selection = Dictionary(uniqueKeysWithValues: value.intents.indices.map {
                ($0, value.intents[$0].requiresConfirmation ? Set<UUID>() : Set(value.intents[$0].targetIDs))
            })
            proposal = value; error = nil
        } catch { self.error = error.localizedDescription; proposal = nil }
    }
    private func apply() {
        guard var proposal, ready else { return }
        for index in proposal.intents.indices where !proposal.intents[index].targetIDs.isEmpty {
            proposal.intents[index].targetIDs = proposal.intents[index].targetIDs.filter { selection[index, default: []].contains($0) }
        }
        saving = true
        Task {
            defer { saving = false }
            do {
                let drafts = InputDraftStore(directory: URL.applicationSupportDirectory.appendingPathComponent("LifeBarInputDrafts", isDirectory: true))
                let service = InputApplicationService(drafts: drafts, coordinator: InputCoordinator(), container: context.container)
                try await drafts.save(InputDraft(id: proposal.requestID, method: .voice, text: text, updatedAt: .now))
                try await service.apply(proposal, confirmed: true)
                text = ""; requestID = ""; applied(); dismiss()
            } catch { self.error = error.localizedDescription }
        }
    }
    private func title(_ action: InputAction) -> String {
        switch action {
        case .consume: "Complete"
        case .open: "Opening date"
        case .completeCycle: "Complete routine / reset"
        case .stillHere: "Still here — dates preserved"
        case .update: "Correct item"
        default: "Update"
        }
    }
}
