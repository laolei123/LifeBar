import SwiftUI

@MainActor
struct AISettingsSection: View {
    @Environment(AIEnvironment.self) private var ai
    @State private var secret = ""
    @State private var status: String?
    var body: some View {
        @Bindable var settings = ai
        Section("AI connection · developer settings") {
            TextField("HTTPS Worker origin", text: $settings.workerURL).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL).disabled(ai.captures.busy || ai.voice.parsing)
            TextField("HTTPS attestation service origin", text: $settings.verifierURL).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL).disabled(ai.captures.busy || ai.voice.parsing)
            SecureField("Worker shared secret", text: $secret)
            Button("Save secret to Keychain") { ai.saveSecret(secret); secret = ""; status = ai.configurationError ?? "Secret saved." }
                .disabled(secret.isEmpty || ai.captures.busy || ai.voice.parsing)
            Button("Check Worker health") {
                Task {
                    do { let result = try await ai.client().checkHealth(); status = "\(result.service): \(result.status)" }
                    catch { status = error.localizedDescription }
                }
            }
            Button("Reset device verification enrollment") { ai.resetAttestation(); status = ai.configurationError }.disabled(ai.captures.busy || ai.voice.parsing)
            Text("Vision: \(ai.quotas.summary(.vision))").font(.caption)
            Text("Voice/text: \(ai.quotas.summary(.nl))").font(.caption)
            if let status { Text(status).font(.caption).textSelection(.enabled) }
            Text("Cloud parsing sends selected images/OCR or text to your configured Worker. Local OCR and Speech run on device. App Attest enrollment must be configured; no client tier override is supported.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
