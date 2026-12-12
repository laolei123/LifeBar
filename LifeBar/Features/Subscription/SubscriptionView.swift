import SwiftUI
import StoreKit
import UIKit

@MainActor
struct SubscriptionView: View {
    @State private var store = SubscriptionStore.shared
    @State private var allowance: [String: Any]?
    @State private var allowanceMessage: String?
    var body: some View {
        List {
            Section("LifeBar Free / Pro") {
                Text("Basic lists, local inventory, LifeBars, Undo and basic sharing stay available on Free. Pro provides a higher server-verified AI allowance. Your saved data stays accessible when Pro ends.")
                if let date = store.proUntil { Text("StoreKit-verified Pro until \(date.formatted(date: .abbreviated, time: .omitted))") }
                else { Text("No active StoreKit-verified Pro subscription.") }
                ForEach(store.products) { product in
                    VStack(alignment: .leading) {
                        Text(product.displayName).font(.headline)
                        Text(product.description).font(.footnote)
                        Button(product.displayPrice + interval(product)) { Task { await store.purchase(product) } }.disabled(store.busy)
                    }
                }
                Button("Restore purchases") { Task { await store.restore() } }.disabled(store.busy)
                Button("Manage subscriptions") { if let url = URL(string: "https://apps.apple.com/account/subscriptions") { UIApplication.shared.open(url) } }
                if let url = store.legalURL("LifeBarPrivacyURL") { Link("Privacy policy", destination: url) }
                if let url = store.legalURL("LifeBarTermsURL") { Link("Terms of use", destination: url) }
                Text("Subscriptions renew automatically unless cancelled in your Apple subscription settings. Billing terms and any eligible offer are shown by Apple before purchase.").font(.footnote)
                if let message = store.message { Text(message).font(.footnote) }
            }
            Section("Verified trial / AI allowance") {
                Button("Check remaining server allowance") { Task { await refreshAllowance() } }
                if let allowance {
                    Text("Server tier: \(allowance["tier"] as? String ?? "unknown")")
                    ForEach(["vision", "nl"], id: \.self) { key in
                        if let quota = allowance[key] as? [String: Any], let remaining = quota["remaining"] as? Int, let limit = quota["limit"] as? Int {
                            Text("\(key == "vision" ? "Photo" : "Voice/text"): \(remaining) of \(limit) remaining")
                            Text("Resets: \(quota["reset"] as? String ?? "unknown")").font(.caption)
                        }
                    }
                }
                if let allowanceMessage { Text(allowanceMessage).font(.footnote) }
                Text("An unavailable server is not an unlimited trial. Local basic features continue offline.").font(.footnote)
            }
        }.navigationTitle("Free and Pro").task { await store.load() }
    }
    private func interval(_ product: Product) -> String {
        guard let period = product.subscription?.subscriptionPeriod else { return "" }
        switch period.unit {
        case .month: return " / \(period.value) month(s)"
        case .year: return " / \(period.value) year(s)"
        case .week: return " / \(period.value) week(s)"
        case .day: return " / \(period.value) day(s)"
        @unknown default: return ""
        }
    }
    private func refreshAllowance() async {
        do {
            let data = try await VoiceLLMClient.configured().serviceRequest(path: "/v2/entitlements", body: Data("{}".utf8))
            allowance = try HouseholdVoiceRuntime.object(data); allowanceMessage = nil
        } catch { allowanceMessage = error.localizedDescription; allowance = nil }
    }
}
