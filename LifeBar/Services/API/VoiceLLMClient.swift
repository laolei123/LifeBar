import Foundation

protocol RequestAuthorizing: Sendable {
    func headers(body: Data, path: String) async throws -> [String: String]
}
// Shared errors used by the preserved concrete App Attest adapter.
enum AIClientError: LocalizedError {
    case configuration, invalidResponse, authentication(String)
    var errorDescription: String? {
        switch self {
        case .configuration: return "Secure online services are not configured. Local features and saved input remain available."
        case .invalidResponse: return "The planning response could not be validated. Nothing changed."
        case .authentication(let text): return text
        }
    }
}
final class NoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
/// Provider keys never enter this client. Only the authenticated application proxy receives context.
actor VoiceLLMClient {
    private let origin: URL
    private let appSecret: String
    private let authorizer: any RequestAuthorizing
    init(origin: URL, appSecret: String, authorizer: any RequestAuthorizing) {
        self.origin = origin; self.appSecret = appSecret; self.authorizer = authorizer
    }
    static func configured() throws -> VoiceLLMClient {
        let defaults = UserDefaults.appGroup
        guard let raw = defaults.string(forKey: "voice.workerOrigin") ?? Bundle.main.object(forInfoDictionaryKey: "LifeBarWorkerOrigin") as? String, let origin = URL(string: raw),
              let verifier = (defaults.string(forKey: "voice.verifierOrigin") ?? Bundle.main.object(forInfoDictionaryKey: "LifeBarVerifierOrigin") as? String).flatMap(URL.init(string:)),
              let secret = try SecureStore.read("voiceAppSecret"), !secret.isEmpty else { throw AIClientError.configuration }
        let id = try SecureStore.deviceID() // preserve existing attested device/quota identity
        return VoiceLLMClient(origin: origin, appSecret: secret, authorizer: AppAttestAuthorizer(verificationURL: verifier, deviceID: id, subscription: StoreKitSubscriptionCredential()))
    }
    func plan(body: Data, capture: Bool = false) async throws -> Data {
        try await post(body: body, path: capture ? "/v2/capture/plan" : "/v2/voice/plan", maxBody: capture ? 8 * 1024 * 1024 : 128 * 1024)
    }
    func serviceRequest(path: String, body: Data) async throws -> Data {
        guard path == "/v2/shared-lists" || path == "/v2/entitlements" || path.range(of: "^/v2/shared-lists/[a-f0-9-]{36}/revoke$", options: .regularExpression) != nil else { throw AIClientError.configuration }
        return try await post(body: body, path: path, maxBody: 128 * 1024)
    }
    private func post(body: Data, path: String, maxBody: Int) async throws -> Data {
        guard origin.scheme == "https", origin.host != nil, origin.user == nil, origin.password == nil,
              origin.query == nil, origin.fragment == nil, origin.path.isEmpty || origin.path == "/", body.count <= maxBody else { throw AIClientError.configuration }
        var request = URLRequest(url: origin.appendingPathComponent(String(path.dropFirst())))
        request.httpMethod = "POST"; request.httpBody = body; request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(appSecret, forHTTPHeaderField: "X-App-Secret")
        for (key, value) in try await authorizer.headers(body: body, path: path) { request.setValue(value, forHTTPHeaderField: key) }
        let (bytes, response) = try await URLSession.shared.bytes(for: request, delegate: NoRedirects())
        guard let response = response as? HTTPURLResponse else { throw AIClientError.invalidResponse }
        guard (200...299).contains(response.statusCode) else {
            throw AIClientError.authentication("Online request failed (HTTP \(response.statusCode)). Input is preserved; no changes were saved. Retry explicitly or use manual entry.")
        }
        var data = Data()
        for try await byte in bytes { guard data.count < 128 * 1024 else { throw AIClientError.invalidResponse }; data.append(byte) }
        return data
    }
}
