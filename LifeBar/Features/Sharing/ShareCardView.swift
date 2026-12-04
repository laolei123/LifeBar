import SwiftUI
import UIKit

extension AppTheme {
    var shareBackgroundAssetName: String { self == .pixel ? "share_bg_pixel" : "share_bg_minimalist" }
}

/// Fixed 4:5 canvas; the same content is used for preview, sharing and PNG export.
@MainActor
struct ShareCardView: View {
    static let exportWidth: CGFloat = 540
    static let exportHeight: CGFloat = 675
    let payload: ShareCardPayload
    let theme: AppTheme
    private var pixel: Bool { theme == .pixel }
    private var ink: Color { pixel ? Color(red: 0.92, green: 0.97, blue: 0.86) : Color(red: 0.12, green: 0.19, blue: 0.22) }
    private var accent: Color { pixel ? Color(red: 0.76, green: 0.95, blue: 0.4) : .teal }
    var body: some View {
        ZStack {
            (pixel ? Color(red: 0.13, green: 0.12, blue: 0.24) : Color(red: 0.96, green: 0.97, blue: 0.94))
            if let background = UIImage(named: theme.shareBackgroundAssetName) {
                Image(uiImage: background).resizable().interpolation(pixel ? .none : .high)
                    .scaledToFill().frame(width: Self.exportWidth, height: Self.exportHeight).clipped().opacity(0.12)
            }
            VStack(spacing: 8) {
                HStack {
                    Text("LIFEBAR").font(cardFont(14, .bold))
                    Spacer()
                    Text(payload.template == .monthly ? "SHELF STATS" : "LITTLE WINS & LESSONS").font(cardFont(11, .semibold))
                }.foregroundStyle(accent)
                Text(payload.title).font(cardFont(30, .black)).lineLimit(1).minimumScaleFactor(0.6)
                Text(payload.subject).font(cardFont(23, .semibold)).multilineTextAlignment(.center)
                    .lineLimit(2).minimumScaleFactor(0.6).frame(height: 46)
                artwork
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Array(payload.metrics.enumerated()), id: \.offset) { _, metric in
                        VStack(spacing: 7) {
                            Text(metric.value).font(cardFont(22, .bold)).lineLimit(1).minimumScaleFactor(0.5)
                            Text(metric.label).font(cardFont(12)).multilineTextAlignment(.center).lineLimit(2)
                        }.frame(maxWidth: .infinity)
                    }
                }.frame(height: 64)
                Text(payload.message).font(cardFont(16, .medium)).multilineTextAlignment(.center)
                    .lineLimit(2).minimumScaleFactor(0.7).frame(height: 42)
                Spacer(minLength: 0)
                Text(payload.footnote).font(cardFont(10)).multilineTextAlignment(.center)
                    .lineLimit(3).minimumScaleFactor(0.7).opacity(0.75)
            }.padding(24)
        }
        .foregroundStyle(ink).fontDesign(pixel ? .monospaced : .default)
        .frame(width: Self.exportWidth, height: Self.exportHeight)
        .overlay { Rectangle().strokeBorder(accent.opacity(pixel ? 0.8 : 0.15), lineWidth: pixel ? 4 : 1) }
        .clipped().environment(\.colorScheme, .light)
    }
    private func cardFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: pixel ? .monospaced : .default)
    }
    private var artwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: pixel ? 2 : 28).fill(accent.opacity(0.07))
            // Intentional quiet canvas while the optional illustration is absent.
            if let image = UIImage(named: payload.template.artworkName) {
                Image(uiImage: image).resizable().interpolation(pixel ? .none : .high).scaledToFit()
            } else {
                if pixel {
                    VStack(spacing: 14) {
                        ForEach(0..<3) { _ in
                            HStack(spacing: 14) { ForEach(0..<5) { _ in Rectangle().fill(accent.opacity(0.05)).frame(width: 22, height: 22) } }
                        }
                    }
                } else {
                    Circle().fill(accent.opacity(0.035)).frame(width: 170)
                    Circle().stroke(accent.opacity(0.07), lineWidth: 1).frame(width: 215)
                }
            }
        }
        .frame(width: 288, height: 216)
        .clipShape(RoundedRectangle(cornerRadius: pixel ? 2 : 28))
        .accessibilityHidden(true)
    }
}
