import WidgetKit
import SwiftUI
import AppIntents
import Foundation

struct LifeBarEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    let pendingIDs: Set<UUID>
    let shared: Bool
}
struct LifeBarProvider: TimelineProvider {
    func placeholder(in context: Context) -> LifeBarEntry { LifeBarEntry(date: .now, snapshot: nil, pendingIDs: [], shared: false) }
    func getSnapshot(in context: Context, completion: @escaping (LifeBarEntry) -> Void) { completion(load(at: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LifeBarEntry>) -> Void) {
        let now = Date.now
        let initial = load(at: now)
        let midnight = LifeBarClock.nextMidnight(after: now)
        var entries = [initial]
        var date = now.addingTimeInterval(3600)
        while date < midnight {
            entries.append(LifeBarEntry(date: date, snapshot: initial.snapshot, pendingIDs: initial.pendingIDs, shared: initial.shared))
            date = date.addingTimeInterval(3600)
        }
        entries.append(LifeBarEntry(date: midnight, snapshot: initial.snapshot, pendingIDs: initial.pendingIDs, shared: initial.shared))
        completion(Timeline(entries: entries, policy: .after(midnight)))
    }
    private func load(at date: Date) -> LifeBarEntry {
        let store = WidgetSnapshotStore()
        do {
            return LifeBarEntry(date: date, snapshot: try store.read(), pendingIDs: Set(try store.pending().map(\.itemID)), shared: store.isShared)
        } catch { return LifeBarEntry(date: date, snapshot: nil, pendingIDs: [], shared: store.isShared) }
    }
}
struct LifeBarWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LifeBarEntry
    private var pixel: Bool { entry.snapshot?.theme == .pixel }
    private var accent: Color { pixel ? .mint : .teal }
    private var urgent: [WidgetItem] { entry.snapshot?.urgentItems(at: entry.date) ?? [] }
    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 8 : 5) {
            HStack {
                Text(pixel ? "LIFEBAR · HP" : "LifeBar").font(.caption.bold())
                Spacer()
                if !entry.pendingIDs.isEmpty { Text("Open to sync").font(.system(size: 9)).foregroundStyle(.secondary) }
                else if entry.snapshot != nil { Text("\(urgent.count) urgent").font(.caption2).foregroundStyle(.secondary) }
            }
            if entry.snapshot == nil || !entry.shared {
                Spacer()
                Text("Open LifeBar").font(.headline)
                Text("Connect your shared shelf.").font(.caption).foregroundStyle(.secondary)
                Spacer()
            } else if urgent.isEmpty {
                Spacer()
                Text("All Fresh!").font(.headline)
                Text("\(entry.snapshot?.totalActiveCount ?? 0) active items · nothing urgent").font(.caption).foregroundStyle(.secondary)
                Spacer()
            } else {
                ForEach(Array(urgent.prefix(family == .systemSmall ? 2 : 3))) { item in
                    HStack(spacing: 8) {
                        if let url = LifeBarRoute.item(item.id).url {
                            Link(destination: url) { itemContent(item) }.buttonStyle(.plain)
                        } else { itemContent(item) }
                        if family == .systemMedium {
                            if entry.pendingIDs.contains(item.id) {
                                Image(systemName: "clock").accessibilityLabel("Queued; open LifeBar to sync")
                            } else if let token = token(for: item), let revision = entry.snapshot?.revision {
                                if item.lifecycle == .expiry {
                                    Button(intent: ConsumeWidgetItemIntent(itemID: item.id, expectedToken: token, revision: revision)) { Image(systemName: "checkmark.circle.fill") }
                                        .accessibilityLabel("Consume \(item.name)")
                                } else {
                                    Button(intent: ResetWidgetCycleIntent(itemID: item.id, expectedToken: token, revision: revision)) { Image(systemName: "arrow.clockwise.circle.fill") }
                                        .accessibilityLabel("Reset \(item.name)")
                                }
                            }
                        }
                    }
                }
            }
        }
        .fontDesign(pixel ? .monospaced : .default).tint(accent)
        .padding(pixel ? 4 : 2)
        .overlay { if pixel { Rectangle().strokeBorder(accent.opacity(0.6), lineWidth: 2) } }
        .containerBackground(for: .widget) { pixel ? Color(red: 0.12, green: 0.12, blue: 0.2) : Color(uiColor: .systemBackground) }
        .environment(\.colorScheme, pixel ? .dark : .light)
        .widgetURL(family == .systemSmall ? (urgent.first.flatMap { LifeBarRoute.item($0.id).url } ?? LifeBarRoute.today.url) : LifeBarRoute.today.url)
    }
    private func token(for item: WidgetItem) -> String? {
        do { return try item.stateToken() } catch { return nil }
    }
    private func itemContent(_ item: WidgetItem) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(item.name).font(.caption.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 2)
                Text(item.hp(at: entry.date), format: .percent.precision(.fractionLength(0))).font(.caption2).monospacedDigit()
            }
            WidgetLifeBar(value: item.hp(at: entry.date), pixel: pixel)
            Text("\(item.remainingLabel(at: entry.date)) · \(item.dateBadge)").font(.system(size: 9)).lineLimit(1).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity)
    }
}
struct WidgetLifeBar: View {
    let value: Double
    let pixel: Bool
    private var color: Color { value <= 0 ? .gray : value < 0.2 ? .red : value < 0.35 ? .orange : value <= 0.5 ? .yellow : .green }
    var body: some View {
        GeometryReader { geometry in
            if pixel {
                HStack(spacing: 2) { ForEach(0..<16) { index in Rectangle().fill(Double(index) / 16 < value ? color : Color.gray.opacity(0.2)) } }
            } else {
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.gray.opacity(0.2))
                    Capsule().fill(color).frame(width: geometry.size.width * CGFloat(max(0, min(1, value))))
                }
            }
        }.frame(height: pixel ? 6 : 4).accessibilityLabel("Life bar").accessibilityValue(value.formatted(.percent))
    }
}
struct LifeBarUrgentWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetBridgeConfig.kind, provider: LifeBarProvider()) { LifeBarWidgetView(entry: $0) }
            .configurationDisplayName("LifeBar · Urgent Shelf")
            .description("Urgent items, shared themes and quick actions queued for LifeBar.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
@main
struct LifeBarWidgetBundle: WidgetBundle { var body: some Widget { LifeBarUrgentWidget() } }
