import Foundation
import CryptoKit
import DeviceCheck

protocol SubscriptionCredentialProviding: Sendable { func signedEntitlement() async throws -> String? }
/// Phase 5 can supply a verified StoreKit JWS. Never invent a client tier header.
struct NoSubscriptionCredential: SubscriptionCredentialProviding {
    func signedEntitlement() async throws -> String? { nil }
}

/// The configurable verification service owns enrollment/challenges; these are
/// deliberately separate from the Worker's two parsing endpoints.
actor AppAttestAuthorizer: RequestAuthorizing {
    private let verificationURL: URL?
    private let deviceID: String
    private let subscription: any SubscriptionCredentialProviding
    private var enrollment: Task<String, Error>?
    init(verificationURL: URL?, deviceID: String, subscription: any SubscriptionCredentialProviding = NoSubscriptionCredential()) {
        self.verificationURL = verificationURL; self.deviceID = deviceID; self.subscription = subscription
    }
    private struct Challenge: Decodable { let id: String; let challenge: String }
    private struct ClientData: Encodable {
        let purpose: String; let deviceId: String; let keyId: String; let challengeId: String; let challenge: String
        let method: String; let path: String; let bodyHash: String
    }
    func headers(body: Data, path: String) async throws -> [String: String] {
        guard DCAppAttestService.shared.isSupported else {
            throw AIClientError.authentication("App Attest is unavailable on this device. Local OCR and saved drafts are still available.")
        }
        let key = try await enrolledKey()
        let bodyHash = SHA256.hash(data: body).map { String(format: "%02x", $0) }.joined()
        let challenge = try await getChallenge(purpose: "assertion", key: key, bodyHash: bodyHash, path: path)
        let data = try encode(ClientData(purpose: "assertion", deviceId: deviceID, keyId: key,
            challengeId: challenge.id, challenge: challenge.challenge, method: "POST", path: path, bodyHash: bodyHash))
        let assertion: Data = try await withCheckedThrowingContinuation { continuation in
            DCAppAttestService.shared.generateAssertion(key, clientDataHash: Data(SHA256.hash(data: data))) { result, error in
                if let error { continuation.resume(throwing: error) }
                else if let result { continuation.resume(returning: result) }
                else { continuation.resume(throwing: AIClientError.invalidResponse) }
            }
        }
        struct Envelope: Encodable { let keyId: String; let assertion: String; let clientData: String }
        let header = try encode(Envelope(keyId: key, assertion: assertion.base64EncodedString(), clientData: data.base64EncodedString())).base64EncodedString()
        guard header.count <= 16000 else { throw AIClientError.invalidResponse }
        var headers = ["X-Device-ID": deviceID, "X-App-Attest": header]
        if let token = try await subscription.signedEntitlement() { headers["X-StoreKit-Entitlement"] = token }
        return headers
    }
    nonisolated static func account(for url: URL) -> String {
        "attestKey-" + SHA256.hash(data: Data(url.absoluteString.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    private func enrolledKey() async throws -> String {
        guard let url = verificationURL, url.scheme == "https", url.host != nil else { throw AIClientError.configuration }
        // Keys are scoped to the verifier URL so staging cannot reuse production enrollment.
        let account = Self.account(for: url)
        if let key = try SecureStore.read(account) { return key }
        if let enrollment { return try await enrollment.value }
        let task = Task { try await enroll(account: account) }; enrollment = task
        defer { enrollment = nil }
        return try await task.value
    }
    private func enroll(account: String) async throws -> String {
        let key: String = try await withCheckedThrowingContinuation { continuation in
            DCAppAttestService.shared.generateKey { key, error in
                if let error { continuation.resume(throwing: error) }
                else if let key { continuation.resume(returning: key) }
                else { continuation.resume(throwing: AIClientError.invalidResponse) }
            }
        }
        let challenge = try await getChallenge(purpose: "enrollment", key: key, bodyHash: "", path: "")
        let data = try encode(ClientData(purpose: "enrollment", deviceId: deviceID, keyId: key,
            challengeId: challenge.id, challenge: challenge.challenge, method: "POST", path: "", bodyHash: ""))
        let attestation: Data = try await withCheckedThrowingContinuation { continuation in
            DCAppAttestService.shared.attestKey(key, clientDataHash: Data(SHA256.hash(data: data))) { result, error in
                if let error { continuation.resume(throwing: error) }
                else if let result { continuation.resume(returning: result) }
                else { continuation.resume(throwing: AIClientError.invalidResponse) }
            }
        }
        struct Registration: Encodable { let deviceId: String; let keyId: String; let attestation: String; let clientData: String }
        _ = try await post("register", data: encode(Registration(deviceId: deviceID, keyId: key,
            attestation: attestation.base64EncodedString(), clientData: data.base64EncodedString())))
        try SecureStore.write(key, key: account)
        return key
    }
    private func getChallenge(purpose: String, key: String, bodyHash: String, path: String) async throws -> Challenge {
        struct Input: Encodable { let purpose: String; let deviceId: String; let keyId: String; let bodyHash: String; let path: String; let method: String }
        let data = try await post("challenge", data: encode(Input(purpose: purpose, deviceId: deviceID, keyId: key,
            bodyHash: bodyHash, path: path, method: "POST")))
        let value = try JSONDecoder().decode(Challenge.self, from: data)
        guard !value.id.isEmpty, value.id.count <= 200, !value.challenge.isEmpty, value.challenge.count <= 1000 else { throw AIClientError.invalidResponse }
        return value
    }
    private func post(_ endpoint: String, data: Data) async throws -> Data {
        guard let base = verificationURL, base.scheme == "https", base.user == nil, base.password == nil,
              base.query == nil, base.fragment == nil else { throw AIClientError.configuration }
        let url = base.appendingPathComponent("v1/app-attest/\(endpoint)")
        var request = URLRequest(url: url); request.httpMethod = "POST"; request.httpBody = data; request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let (responseData, response) = try await URLSession.shared.data(for: request, delegate: NoRedirects())
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode), responseData.count <= 32000 else {
            throw AIClientError.authentication("Device enrollment or challenge failed. Your draft is saved.")
        }
        return responseData
    }
    private func encode<T: Encodable>(_ input: T) throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]; return try encoder.encode(input)
    }
}
