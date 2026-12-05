import Foundation
import Observation

enum LifeBarTheme: String, Codable, CaseIterable, Identifiable, Sendable {
    case minimal, pixel, bloom, paws
    var id: String { rawValue }
    var title: String {
        switch self { case .minimal: "Minimal"; case .pixel: "8-Bit"; case .bloom: "Bloom"; case .paws: "Paws" }
    }
    var usesSegments: Bool { self == .pixel }
    /// Themes affect presentation only; none may add punitive mechanics or suppress safety information.
    var illustrationSlot: String { "theme_\(rawValue)" }
}
@MainActor @Observable
final class ThemeManager {
    private let defaults: UserDefaults
    var selected: LifeBarTheme { didSet { defaults.set(selected.rawValue, forKey: DefaultsKey.selectedTheme) } }
    init(defaults: UserDefaults = .appGroup) {
        self.defaults = defaults
        let raw = defaults.string(forKey: DefaultsKey.selectedTheme)
        selected = raw == "minimalist" ? .minimal : LifeBarTheme(rawValue: raw ?? "") ?? .minimal
    }
}

struct UsageEntitlement: Equatable, Sendable {
    var activeItemLimit: Int? = nil
    var cloudRequestLimit: Int? = nil
}
protocol EntitlementProviding: Sendable {
    func entitlement() async throws -> UsageEntitlement
}
struct UnrestrictedDevelopmentEntitlement: EntitlementProviding {
    func entitlement() async throws -> UsageEntitlement { UsageEntitlement() }
}

/// Presentation tokens only. Native Dynamic Type fonts and Reduce Motion-aware views remain a UI requirement.
struct ThemeTokens: Equatable, Sendable {
    var accentHex: String
    var canvasHex: String
    var cornerRadius: Double
    var monospaced: Bool
    var estimatedOpacity: Double = 0.55
}
extension LifeBarTheme {
    var tokens: ThemeTokens {
        switch self {
        case .minimal: ThemeTokens(accentHex: "236859", canvasHex: "F8FAF9", cornerRadius: 16, monospaced: false)
        case .pixel: ThemeTokens(accentHex: "32654A", canvasHex: "F0F2E8", cornerRadius: 0, monospaced: true)
        case .bloom: ThemeTokens(accentHex: "715268", canvasHex: "FCF7F9", cornerRadius: 20, monospaced: false)
        case .paws: ThemeTokens(accentHex: "76522C", canvasHex: "FBF7EE", cornerRadius: 20, monospaced: false)
        }
    }
}
