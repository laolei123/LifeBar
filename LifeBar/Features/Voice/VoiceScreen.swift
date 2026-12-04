import SwiftUI

@MainActor
struct VoiceScreen: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(AIEnvironment.self) private var ai
    @Environment(InventoryViewModel.self) private var inventory
    @State private var speech = SpeechController()
    @State private var confirmationIndex: Int?
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Say it, type it, or paste it.").font(.title2.bold())
                    TextEditor(text: Binding(get: { ai.voice.draft.text }, set: { ai.voice.edit($0) }))
                        .frame(minHeight: 150).padding(8).overlay(RoundedRectangle(cornerRadius: 12).stroke(.secondary))
                        .accessibilityLabel("Editable command transcript").disabled(speech.isRecording || !ai.voice.ready)
                    HStack {
                        Button(speech.isRecording ? "Stop recording" : "Record on device", systemImage: speech.isRecording ? "stop.fill" : "mic") {
                            if speech.isRecording { speech.stop() }
                            else {
                                let prefix = ai.voice.draft.text
                                Task { await speech.start { ai.voice.edit(prefix.isEmpty ? $0 : prefix + " " + $0) } }
                            }
                        }.buttonStyle(.bordered).disabled(ai.voice.parsing || !ai.voice.ready)
                        Button("Parse") { speech.stop(); Task { await ai.voice.parse(inventory: inventory) } }
                            .buttonStyle(.borderedProminent).disabled(ai.voice.parsing || ai.voice.draft.text.isEmpty || !ai.voice.ready)
                    }
                    Text(ai.quotas.summary(.nl)).font(.caption).foregroundStyle(.secondary)
                    if ai.voice.parsing { ProgressView("Planning changes…") }
                    if let message = speech.message { Text(message).font(.caption).foregroundStyle(.orange) }
                    if let message = ai.voice.message { Text(message).foregroundStyle(.orange).textSelection(.enabled) }
                    if let result = ai.voice.queryResult { Text(result).textSelection(.enabled).themeCard() }
                    if ai.voice.draft.text != ai.voice.draft.parsedText, !ai.voice.draft.operations.isEmpty {
                        Text("Transcript changed. Parse again before applying this plan.").foregroundStyle(.orange)
                    }
                    ForEach(Array(ai.voice.draft.operations.enumerated()), id: \.element.id) { index, pending in
                        VStack(alignment: .leading, spacing: 12) {
                            Label(pending.operation.operation.rawValue, systemImage: pending.applied ? "checkmark.circle.fill" : "list.bullet")
                                .font(.headline)
                            if let name = pending.operation.targetName { Text(name) }
                            if let quantity = pending.operation.quantity { Text("Quantity: \(quantity.formatted())") }
                            if let clarification = pending.operation.clarification { Text(clarification).font(.caption).foregroundStyle(.orange) }
                            if let row = pending.reviewItem {
                                ReviewRowEditor(row: row, duplicate: inventory.items.contains { $0.status == .active && $0.name.localizedCaseInsensitiveCompare(row.source.name) == .orderedSame }) {
                                    ai.voice.updateReview($0, index: index)
                                }.disabled(pending.applied)
                            } else if pending.operation.operation != .Query {
                                Picker("Batch", selection: Binding(get: { pending.operation.targetId }, set: { ai.voice.selectTarget($0, index: index) })) {
                                    Text("Choose a batch").tag(nil as UUID?)
                                    ForEach(inventory.items.filter { $0.status == .active || (pending.operation.operation == .Reset && $0.lifeBarType == .cycle) }) { item in
                                        Text("\(item.name) · Qty \(item.quantity.formatted()) · \(item.location.rawValue) · \(item.expiryDate.formatted(date: .abbreviated, time: .omitted))").tag(Optional(item.id))
                                    }
                                }.disabled(pending.applied)
                            }
                            if !pending.applied {
                                Button("Review & apply") { confirmationIndex = index }
                                    .buttonStyle(.borderedProminent)
                                    .disabled(ai.voice.draft.parsedText != ai.voice.draft.text)
                            } else { Text(inventory.undoneAIRequests.contains(pending.id) ? "Undone · use a new command to repeat" : "Applied · Undo is available below").font(.caption).foregroundStyle(.green) }
                        }.themeCard()
                    }
                }.padding()
            }
            .navigationTitle("Say & type")
            .toolbar { Button("Done") { speech.stop(); dismiss() } }
            .task {
                do { await ai.voice.connect(client: try ai.client()) }
                catch { await ai.voice.connect(client: nil); ai.voice.message = error.localizedDescription }
            }
            .onDisappear { speech.stop() }
            .onChange(of: scenePhase) { _, phase in if phase != .active { speech.stop() } }
            .confirmationDialog("Apply this operation to the selected batch?", isPresented: Binding(
                get: { confirmationIndex != nil }, set: { if !$0 { confirmationIndex = nil } }
            ), titleVisibility: .visible) {
                Button("Confirm operation") {
                    if let index = confirmationIndex { Task { await ai.voice.apply(index: index, confirmed: true, inventory: inventory) } }
                    confirmationIndex = nil
                }
            } message: { Text("Partial quantities reduce only that quantity. Destructive changes always require this confirmation; the local Undo engine records every change.") }
        }
    }
}
