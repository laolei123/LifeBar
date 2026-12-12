import Foundation
import StoreKit
import Observation

/// StoreKit verifies transactions; only the server verifier can grant a server Pro quota.
@MainActor
@Observable
final class SubscriptionStore {
    static let shared = SubscriptionStore()
    static var productIDs: [String] {
        if let configured = Bundle.main.object(forInfoDictionaryKey: "LifeBarProProductIDs") as? [String], !configured.isEmpty { return configured }
        return ["com.leisir.lifebar.pro.monthly", "com.leisir.lifebar.pro.yearly"]
    }
    var products: [Product] = []
    var proUntil: Date?
    var message: String?
    var busy = false
    @ObservationIgnored private var updates: Task<Void, Never>?
    private init() {
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = result, Self.productIDs.contains(transaction.productID) {
                    await transaction.finish(); await self.refresh()
                }
            }
        }
    }
    func load() async {
        message = nil
        busy = true; defer { busy = false }
        do {
            products = try await Product.products(for: Self.productIDs).filter { $0.type == .autoRenewable }.sorted { $0.price < $1.price }
            await refresh()
            if products.isEmpty { message = "Subscriptions are not configured in the App Store for this build. Local lists, inventory, sharing and Undo remain available." }
        } catch { message = error.localizedDescription }
    }
    func refresh() async {
        var expiry: Date?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result, Self.productIDs.contains(transaction.productID), transaction.revocationDate == nil,
                  !transaction.isUpgraded, let until = transaction.expirationDate, until > .now else { continue }
            expiry = max(expiry ?? .distantPast, until)
        }
        proUntil = expiry
    }
    func purchase(_ product: Product) async {
        guard !busy, Self.productIDs.contains(product.id), legalURL("LifeBarPrivacyURL") != nil, legalURL("LifeBarTermsURL") != nil else { message = "Subscription/legal setup is incomplete. No purchase started."; return }
        busy = true; defer { busy = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                guard case .verified(let transaction) = verification, transaction.productID == product.id else { throw AIClientError.authentication("Apple could not verify this purchase. Pro has not been granted.") }
                await transaction.finish(); await refresh(); message = "Purchase verified by StoreKit. Server allowances require independent entitlement verification."
            case .pending: message = "Purchase is pending approval. No Pro entitlement is assumed."
            case .userCancelled: message = "Purchase cancelled."
            @unknown default: message = "Purchase not completed. Try again later."
            }
        } catch { message = error.localizedDescription }
    }
    func restore() async {
        guard !busy else { return }; busy = true; defer { busy = false }
        do { try await AppStore.sync(); await refresh(); message = proUntil == nil ? "No active verified subscription found." : "Verified subscription restored." }
        catch { message = error.localizedDescription }
    }
    func legalURL(_ key: String) -> URL? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: key) as? String, let url = URL(string: raw), url.scheme == "https", let host = url.host,
              !host.contains("yourcompany"), !host.contains("example."), url.user == nil, url.password == nil else { return nil }
        return url
    }
}
struct StoreKitSubscriptionCredential: SubscriptionCredentialProviding {
    func signedEntitlement() async throws -> String? {
        var selected: (Date, String)?
        let ids = await SubscriptionStore.productIDs
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result, ids.contains(transaction.productID), transaction.revocationDate == nil,
                  !transaction.isUpgraded, let expiry = transaction.expirationDate, expiry > .now else { continue }
            if let previous = selected { if expiry > previous.0 { selected = (expiry, result.jwsRepresentation) } }
            else { selected = (expiry, result.jwsRepresentation) }
        }
        return selected?.1
    }
}
