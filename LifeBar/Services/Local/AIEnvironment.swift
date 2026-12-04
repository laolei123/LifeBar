import Foundation
import Observation

@MainActor
@Observable
final class AIEnvironment {
    var workerURL: String { didSet { defaults.set(workerURL, forKey: "workerURL") } }
    var verifierURL: String { didSet { defaults.set(verifierURL, forKey: "verifierURL") } }
    var configurationError: String?
    let quotas: QuotaStore
    let captures: CaptureSessionModel
    let voice: VoiceCommandModel
    let drafts: DraftStore
    let corrections: CorrectionMemoryStore
    @ObservationIgnored private var requestAuthorizer: AppAttestAuthorizer?
    @ObservationIgnored private var authorizerOrigin: String?
    @ObservationIgnored private let defaults: UserDefaults
    init(defaults: UserDefaults = .appGroup) {
        self.defaults = defaults
        workerURL = defaults.string(forKey: "workerURL") ?? ""
        verifierURL = defaults.string(forKey: "verifierURL") ?? ""
        quotas = QuotaStore(defaults: defaults)
        let base = URL.applicationSupportDirectory.appendingPathComponent("LifeBar", isDirectory: true)
        drafts = DraftStore(directory: base.appendingPathComponent("Drafts", isDirectory: true))
        corrections = CorrectionMemoryStore(url: base.appendingPathComponent("Corrections.json"))
        captures = CaptureSessionModel(store: drafts, corrections: corrections)
        voice = VoiceCommandModel(store: drafts)
    }
    func saveSecret(_ value: String) {
        do { try SecureStore.write(value, key: "workerSecret"); configurationError = nil }
        catch { configurationError = "Could not save the secret in Keychain." }
    }
    func resetAttestation() {
        guard let url = URL(string: verifierURL), url.scheme == "https" else { configurationError = "Set the verification service URL first."; return }
        do {
            try SecureStore.delete(AppAttestAuthorizer.account(for: url)); requestAuthorizer = nil
            configurationError = "Enrollment reset. Reopen Snap or Say and retry. Device identity and quota are unchanged."
        } catch { configurationError = error.localizedDescription }
    }
    func client() throws -> LifeBarAPIClient {
        let id = try SecureStore.deviceID()
        if requestAuthorizer == nil || authorizerOrigin != verifierURL {
            requestAuthorizer = AppAttestAuthorizer(verificationURL: URL(string: verifierURL), deviceID: id)
            authorizerOrigin = verifierURL
        }
        guard let requestAuthorizer else { throw AIClientError.configuration }
        return LifeBarAPIClient(configuration: .init(baseURL: URL(string: workerURL), sharedSecret: try SecureStore.read("workerSecret") ?? ""),
            authorizer: requestAuthorizer, quotas: quotas)
    }
}
