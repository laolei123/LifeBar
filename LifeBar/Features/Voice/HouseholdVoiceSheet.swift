import SwiftUI
import SwiftData

/// The global voice entry uses the same writer as manual inventory and durable Undo.
/// Only final transcripts execute; partial recognition never writes data.
@MainActor
struct HouseholdVoiceSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var speech = SpeechController()
    @AppStorage("household.voiceDraft") private var text = ""
    @AppStorage("household.voiceEvent") private var event = ""
    @AppStorage("household.voiceSubmittedText") private var submittedText = ""
    @State private var response = "Say what you need, bought, used, or want to change."
    @State private var saving = false
    let applied: @MainActor () -> Void
    var body: some View {
        NavigationStack {
            Form {
                Section("Speak naturally") {
                    Button(speech.isRecording ? "Stop and use transcript" : "Start speaking", systemImage: speech.isRecording ? "stop.circle" : "mic.fill") {
                        if speech.isRecording { speech.stop(); submit() }
                        else {
                            event = UUID().uuidString
                            Task { await speech.start { text = $0 } }
                        }
                    }.disabled(saving)
                    TextEditor(text: $text).frame(minHeight: 90).accessibilityLabel("Voice transcript or typed command").disabled(saving)
                    Button("Use text", action: submit).disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || saving)
                    if let message = speech.message { Text(message).font(.footnote) }
                } footer: {
                    Text("Supported low-risk changes save automatically after a final transcript. If a reference is unclear, nothing is changed. You can continue with a correction or say undo.")
                }
                Section("Assistant") { Text(response).accessibilityLabel("Assistant response: \(response)") }
                Button("Undo last saved change") {
                    do { response = try ItemOperations(container: context.container).undo() ? "Undone." : "Nothing to undo."; applied() }
                    catch { response = error.localizedDescription }
                }.disabled(saving)
            }
            .navigationTitle("Household assistant")
            .interactiveDismissDisabled(saving)
            .onChange(of: text) { _, value in if !saving && value != submittedText { event = UUID().uuidString } }
            .onChange(of: speech.finalTranscript) { _, value in
                if let value, !value.isEmpty { text = value; submit() }
            }
            .onChange(of: scenePhase) { _, phase in if phase != .active { speech.stop() } }
            .onDisappear { speech.stop() }
        }
    }
    private func submit() {
        guard !saving, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        speech.stop(); saving = true
        let id = UUID(uuidString: event) ?? UUID(); event = id.uuidString
        submittedText = text // a deferred transcript UI update must not manufacture a new retry identity
        let input = text
        Task {
            defer { saving = false }
            do {
                let client = try VoiceLLMClient.configured()
                response = try await ItemOperations(container: context.container).executeHouseholdLLM(text: input, eventID: id, planningID: UUID(), client: client)
                applied()
            } catch { response = error.localizedDescription }
        }
    }
}
