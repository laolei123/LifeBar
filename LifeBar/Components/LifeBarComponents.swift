import SwiftUI

@MainActor
struct ThemeCard: ViewModifier {
    @Environment(ThemeManager.self) private var theme
    func body(content: Content) -> some View {
        content.padding(16)
            .background(Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: theme.cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: theme.cornerRadius)
                    .strokeBorder(theme.isPixel ? theme.accent : Color.clear, lineWidth: 2)
            }
    }
}

extension View {
    @MainActor func themeCard() -> some View { modifier(ThemeCard()) }
}

@MainActor
struct LifeBarGauge: View {
    @Environment(ThemeManager.self) private var theme
    let percentage: Double
    let frozen: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var value: Double { percentage.isFinite ? max(0, min(1, percentage)) : 0 }

    var body: some View {
        let color = theme.lifeColor(value, frozen: frozen)
        Group {
            if theme.isPixel {
                HStack(spacing: 3) {
                    ForEach(0..<20) { index in
                        Rectangle().fill(Double(index) / 20 < value ? color : Color.gray.opacity(0.18))
                    }
                }
            } else {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.gray.opacity(0.18))
                        Capsule().fill(color).frame(width: geometry.size.width * CGFloat(value))
                    }
                }
            }
        }
        .frame(height: theme.isPixel ? 14 : 9)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(frozen ? "Paused life bar" : "Life bar")
        .accessibilityValue(value.formatted(.percent.precision(.fractionLength(0))))
    }
}

@MainActor
struct InventoryRow: View {
    @Environment(ThemeManager.self) private var theme
    @Environment(InventoryViewModel.self) private var store
    let item: ItemSnapshot
    let now: Date
    let batchCount: Int
    let edit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: IconCatalog.symbolName(for: item.icon, category: item.category))
                    .font(.title2).foregroundStyle(theme.accent).accessibilityHidden(true)
                Button(action: edit) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name).font(.headline)
                        Text("\(item.location.rawValue) · Qty \(item.quantity.formatted())")
                            .font(.caption).foregroundStyle(.secondary)
                        if batchCount > 1 {
                            Text("Batch \(item.id.uuidString.prefix(4)) · \(batchCount) batches")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain).accessibilityHint("Edit item")
                Button {
                    if store.perform(.consume(item.id), message: "Marked consumed") { theme.feedback() }
                } label: { Image(systemName: "checkmark.circle.fill").font(.title2) }
                .buttonStyle(.borderless).tint(.green)
                .accessibilityLabel("Consume \(item.name)")
            }
            LifeBarGauge(percentage: item.progress(at: now), frozen: item.isFrozen)
            HStack {
                Text(item.remaining(at: now)).font(.subheadline.weight(.semibold))
                Spacer()
                Text(item.progress(at: now), format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(item.dateBadge).font(.caption.weight(.medium))
                Text(item.expiryDate, format: .dateTime.month(.abbreviated).day().year())
                    .font(.caption).foregroundStyle(.secondary)
                if item.isUnopened { Text("Unopened").font(.caption).foregroundStyle(.secondary) }
                if item.isSample { Text("Sample · excluded from value totals").font(.caption2).foregroundStyle(.secondary) }
            }
        }
        .themeCard()
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            Button("Consume", systemImage: "checkmark") { act(.consume(item.id), "Marked consumed") }.tint(.green)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) { act(.discard(item.id), "Marked discarded") } label: { Label("Discard", systemImage: "trash") }
            if item.lifeBarType == .cycle {
                Button("Reset", systemImage: "arrow.clockwise") { act(.reset(item.id), "Cycle reset") }.tint(.blue)
            } else {
                Button(item.isFrozen ? "Unfreeze" : "Freeze", systemImage: "snowflake") {
                    if store.freeze(item) { theme.feedback() }
                }.tint(.cyan)
                .disabled(!item.isFrozen && item.expiryDate <= now)
            }
        }
    }

    private func act(_ command: ItemOperations.Command, _ message: String) {
        if store.perform(command, message: message) { theme.feedback() }
    }
}

@MainActor
struct UndoNotice: View {
    @State private var sharePayload: ShareCardPayload?
    @Environment(ThemeManager.self) private var theme
    @Environment(InventoryViewModel.self) private var store
    var body: some View {
        if let toast = store.toast {
            HStack {
                Text(toast.message).font(.subheadline)
                Spacer()
                if let payload = store.lastShareCard {
                    Button("Share") { sharePayload = payload }.accessibilityLabel("Preview Fun Share Card")
                }
                Button("Undo") { store.undo(); theme.feedback() }.fontWeight(.semibold)
                Button { store.toast = nil } label: { Image(systemName: "xmark") }
                    .accessibilityLabel("Dismiss notification")
            }
            .padding(12).background(.regularMaterial, in: RoundedRectangle(cornerRadius: theme.cornerRadius))
            .padding(.horizontal).padding(.vertical, 6)
            .accessibilityElement(children: .contain)
            .sheet(item: $sharePayload) { ShareCardSheet(payload: $0, initialTheme: theme.theme) }
        }
    }
}
