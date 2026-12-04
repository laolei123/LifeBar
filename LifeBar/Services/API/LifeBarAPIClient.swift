import Foundation

protocol LifeBarAPI: Sendable {
    func checkHealth() async throws -> HealthDTO
    func parseVision(imageData: Data, locale: String, timezone: String, localOcrHint: String?) async throws -> WorkerEnvelope<VisionResultDTO>
    func parseNaturalLanguage(text: String, inventorySummary: [InventorySummaryDTO], timezone: String) async throws -> WorkerEnvelope<NLResultDTO>
}
protocol RequestAuthorizing: Sendable {
    func headers(body: Data, path: String) async throws -> [String: String]
}
final class NoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
actor LifeBarAPIClient: LifeBarAPI {
    struct Configuration: Sendable { let baseURL: URL?; let sharedSecret: String }
    private let configuration: Configuration
    private let authorizer: any RequestAuthorizing
    private let quotas: any QuotaRecording
    private let session: URLSession
    init(configuration: Configuration, authorizer: any RequestAuthorizing, quotas: any QuotaRecording, session: URLSession = .shared) {
        self.configuration = configuration; self.authorizer = authorizer; self.quotas = quotas; self.session = session
    }
    func checkHealth() async throws -> HealthDTO {
        let (data, _) = try await send(path: "/v1/health", body: nil)
        return try JSONDecoder().decode(HealthDTO.self, from: data)
    }
    func parseVision(imageData: Data, locale: String, timezone: String, localOcrHint: String?) async throws -> WorkerEnvelope<VisionResultDTO> {
        struct Input: Encodable { let imageBase64: String; let mimeType: String; let locale: String; let timezone: String; let localOcrHint: String? }
        guard imageData.count <= 2_000_000 else { throw AIClientError.payloadTooLarge }
        let input = Input(imageBase64: imageData.base64EncodedString(), mimeType: "image/jpeg", locale: locale, timezone: timezone,
                          localOcrHint: localOcrHint.map { String($0.prefix(16000)) })
        return try await parse(input, path: "/v1/vision/parse", endpoint: .vision)
    }
    func parseNaturalLanguage(text: String, inventorySummary: [InventorySummaryDTO], timezone: String) async throws -> WorkerEnvelope<NLResultDTO> {
        struct Input: Encodable { let text: String; let inventory: [InventorySummaryDTO]; let timezone: String }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, text.count <= 8000,
              inventorySummary.count <= 200 else { throw AIClientError.invalidResponse }
        return try await parse(Input(text: text, inventory: inventorySummary, timezone: timezone), path: "/v1/nl/parse", endpoint: .nl)
    }
    private func parse<Input: Encodable, Value: Codable & Sendable>(_ input: Input, path: String, endpoint: WorkerEndpoint) async throws -> WorkerEnvelope<Value> {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let body = try encoder.encode(input)
        guard body.count <= (endpoint == .vision ? 4 * 1024 * 1024 : 128 * 1024) else { throw AIClientError.payloadTooLarge }
        let (data, response) = try await send(path: path, body: body, endpoint: endpoint)
        do {
            let result = try JSONDecoder().decode(WorkerEnvelope<Value>.self, from: data)
            if var quota = QuotaSnapshot.parse(response) {
                quota.providerUsed = result.meta.providerUsed
                await quotas.record(quota, endpoint: endpoint)
            }
            return result
        } catch { throw AIClientError.invalidResponse }
    }
    private func send(path: String, body: Data?, endpoint: WorkerEndpoint? = nil) async throws -> (Data, HTTPURLResponse) {
        guard let base = configuration.baseURL, base.scheme == "https", base.host != nil, (base.path.isEmpty || base.path == "/"),
              base.user == nil, base.password == nil, base.query == nil, base.fragment == nil,
              var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else { throw AIClientError.configuration }
        components.path = path
        guard let url = components.url else { throw AIClientError.configuration }
        var request = URLRequest(url: url); request.timeoutInterval = 30
        request.httpMethod = body == nil ? "GET" : "POST"; request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            guard !configuration.sharedSecret.isEmpty else { throw AIClientError.configuration }
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(configuration.sharedSecret, forHTTPHeaderField: "X-App-Secret")
            for (name, value) in try await authorizer.headers(body: body, path: path) { request.setValue(value, forHTTPHeaderField: name) }
        }
        do {
            let (data, rawResponse) = try await session.data(for: request, delegate: NoRedirects())
            guard let response = rawResponse as? HTTPURLResponse, data.count <= 1024 * 1024 else { throw AIClientError.invalidResponse }
            if let endpoint, let value = QuotaSnapshot.parse(response) { await quotas.record(value, endpoint: endpoint) }
            if !(200...299).contains(response.statusCode) {
                let detail: WorkerErrorEnvelope.Detail?
                do { detail = try JSONDecoder().decode(WorkerErrorEnvelope.self, from: data).error }
                catch { detail = nil }
                throw AIClientError.http(response.statusCode, detail?.code ?? "HTTP_ERROR", detail?.message ?? "Cloud parsing failed.",
                                         response.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init))
            }
            return (data, response)
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost: throw AIClientError.offline
            case .timedOut: throw AIClientError.timedOut
            case .cancelled: throw CancellationError()
            default: throw error
            }
        }
    }
}
