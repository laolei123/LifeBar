import Foundation
import Observation

protocol QuotaRecording: Sendable {
    @MainActor func record(_ snapshot: QuotaSnapshot, endpoint: WorkerEndpoint)
}
/// No StoreKit tier claims: a tier hint is derived only from verified Worker limits.
@MainActor
@Observable
final class QuotaStore: QuotaRecording {
    private(set) var values: [WorkerEndpoint: QuotaSnapshot] = [:]
    @ObservationIgnored private let defaults: UserDefaults
    init(defaults: UserDefaults = .appGroup) {
        self.defaults = defaults
        if let data = defaults.data(forKey: "workerQuotas") {
            do { values = try JSONDecoder().decode([WorkerEndpoint: QuotaSnapshot].self, from: data) }
            catch { values = [:] }
        }
    }
    func record(_ snapshot: QuotaSnapshot, endpoint: WorkerEndpoint) {
        var latest = snapshot
        if latest.providerUsed == nil { latest.providerUsed = values[endpoint]?.providerUsed }
        values[endpoint] = latest
        do { defaults.set(try JSONEncoder().encode(values), forKey: "workerQuotas") }
        catch { /* In-memory status remains usable; no item data is affected. */ }
    }
    func summary(_ endpoint: WorkerEndpoint) -> String {
        guard let value = values[endpoint], value.reset > .now else { return "Quota refreshes on the next cloud request" }
        return "\(value.remaining) / \(value.limit) remaining · \(value.limit == 100 || value.limit == 300 ? "Pro" : "Free")"
    }
}
