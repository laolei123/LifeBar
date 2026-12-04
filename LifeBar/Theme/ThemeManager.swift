import Foundation
import Observation
import SwiftUI
import UIKit

enum AppTheme: String, CaseIterable, Identifiable {
    case minimalist = "Minimalist", pixel = "Retro Pixel"
    var id: String { rawValue }
}

@MainActor
@Observable
final class ThemeManager {
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored var onThemeChange: ((AppTheme) -> Void)?
    var theme: AppTheme { didSet { defaults.set(theme.rawValue, forKey: DefaultsKey.selectedTheme); onThemeChange?(theme) } }
    var hapticsEnabled: Bool { didSet { defaults.set(hapticsEnabled, forKey: DefaultsKey.hapticsEnabled) } }
    var isPixel: Bool { theme == .pixel }
    var cornerRadius: CGFloat { isPixel ? 2 : 20 }
    var accent: Color { isPixel ? Color(red: 0.35, green: 0.3, blue: 0.8) : .teal }
    var textFont: Font { isPixel ? .system(.body, design: .monospaced) : .body }

    init(defaults: UserDefaults = .appGroup) {
        self.defaults = defaults
        // Phase 1 stored the identifier "pixel" rather than the display value.
        let raw = defaults.string(forKey: DefaultsKey.selectedTheme)
        theme = AppTheme(rawValue: raw ?? "") ?? (raw == "pixel" ? .pixel : .minimalist)
        hapticsEnabled = defaults.object(forKey: DefaultsKey.hapticsEnabled) as? Bool ?? true
    }

    func feedback() {
        guard hapticsEnabled else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    func lifeColor(_ percentage: Double, frozen: Bool) -> Color {
        if frozen { return .cyan }
        if percentage <= 0 { return .gray }
        if percentage > 0.5 { return .green }
        if percentage >= 0.35 { return .yellow }
        if percentage >= 0.2 { return .orange }
        return .red
    }
}
