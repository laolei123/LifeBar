import WidgetKit
import SwiftUI

struct LifeBarEntry: TimelineEntry { let date: Date; let snapshot: WidgetSnapshot? }
struct LifeBarProvider: TimelineProvider {
    func placeholder(in context: Context) -> LifeBarEntry { LifeBarEntry(date: .now, snapshot: nil) }
    func getSnapshot(in context: Context, completion: @escaping (LifeBarEntry) -> Void) { completion(load()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LifeBarEntry>) -> Void) {
        let entry = load(), now = Date()
        let entries = (0..<24).map { LifeBarEntry(date: now.addingTimeInterval(Double($0) * 3600), snapshot: entry.snapshot) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(24 * 3600))))
    }
    private func load() -> LifeBarEntry {
        do { return LifeBarEntry(date: .now, snapshot: try WidgetSnapshotStore().read()) }
        catch { return LifeBarEntry(date: .now, snapshot: nil) }
    }
}
struct LifeBarWidgetView: View {
    let entry: LifeBarEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("LifeBar").font(.headline)
            if let snapshot = entry.snapshot {
                if snapshot.rows.isEmpty { Text("No tracked dates. Add a LifeBar whenever useful.").font(.caption) }
                ForEach(Array(snapshot.rows.sorted { $0.deadline < $1.deadline }.prefix(family == .systemSmall ? 2 : 3))) { row in
                    Link(destination: URL(string: "lifebar://item/" + row.id.uuidString) ?? URL(fileURLWithPath: "/")) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.name).font(.caption.bold()).lineLimit(1).privacySensitive()
                            if let progress = row.progress(at: entry.date) { ProgressView(value: progress) }
                            Text((row.estimated ? "Estimated · " : "") + row.meaning).font(.caption2).lineLimit(1)
                            Text(row.deadline, style: .date).font(.caption2)
                        }
                    }.buttonStyle(.plain)
                }
                Text("Recorded dates are not stock or safety guarantees.").font(.system(size: 8)).foregroundStyle(.secondary)
            } else { Text("Open LifeBar to refresh your saved dates.").font(.caption) }
        }
        .fontDesign(entry.snapshot?.theme == "pixel" ? .monospaced : .default)
        .containerBackground(for: .widget) { Color(uiColor: .systemBackground) }
        .widgetURL(URL(string: "lifebar://today"))
    }
}
@main
struct LifeBarDateWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LifeBarDates", provider: LifeBarProvider()) { LifeBarWidgetView(entry: $0) }
            .configurationDisplayName("LifeBar dates").description("Your optional expiration and replacement dates.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
