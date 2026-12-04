import SwiftUI

@MainActor
struct InventoryScreen: View {
    @Environment(ThemeManager.self) private var theme
    @Environment(InventoryViewModel.self) private var store
    let today: Bool
    let now: Date
    @Binding var route: RootView.SheetRoute?
    @State private var search = ""
    @State private var category: ItemCategory?
    @State private var location: StorageLocation?

    private var filtered: [ItemSnapshot] {
        InventoryFilter(search: search, category: category, location: location)
            .apply(to: store.items, at: now, urgentOnly: today)
    }

    var body: some View {
        NavigationStack {
            List {
                if today {
                    Section {
                        Text("A little attention goes a long way.")
                            .font(.title2.weight(.semibold)).padding(.vertical, 8)
                        Text("Dates are reminders, not food-safety assessments.").font(.caption).foregroundStyle(.secondary)
                    }.listRowBackground(Color.clear).listRowSeparator(.hidden)
                } else {
                    Section {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                chip("All categories", selected: category == nil) { category = nil }
                                ForEach(ItemCategory.allCases) { value in
                                    chip(value.displayName, selected: category == value) { category = value }
                                }
                            }
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                chip("All locations", selected: location == nil) { location = nil }
                                ForEach(StorageLocation.allCases) { value in
                                    chip(value.rawValue, selected: location == value) { location = value }
                                }
                            }
                        }
                    }.listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
                if filtered.isEmpty {
                    ContentUnavailableView(today ? "All caught up" : "No matching items",
                        systemImage: today ? "checkmark.seal" : "shippingbox",
                        description: Text(today ? "Your urgent list is clear. Browse My Items or add something new." : "Try another filter or add your first item."))
                        .listRowBackground(Color.clear)
                }
                ForEach(filtered) { item in
                    InventoryRow(item: item, now: now, batchCount: batchCount(item)) { route = .edit(item) }
                }
            }
            .listStyle(.plain)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(today ? "Today" : "My Items")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { route = .settings }.labelStyle(.iconOnly)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if today {
                        Button("Quick Check-in", systemImage: "checklist") { route = .checkIn }
                    } else {
                        Button("Quick Add", systemImage: "plus") { route = .presets }
                    }
                }
            }
            .modifier(InventorySearch(enabled: !today, text: $search))
        }
    }

    private func batchCount(_ item: ItemSnapshot) -> Int {
        store.items.filter { $0.status == .active && $0.category == item.category && $0.name.localizedCaseInsensitiveCompare(item.name) == .orderedSame }.count
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action).font(.caption.weight(.semibold))
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(selected ? theme.accent.opacity(0.18) : Color.gray.opacity(0.1), in: Capsule())
            .buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct InventorySearch: ViewModifier {
    let enabled: Bool
    @Binding var text: String
    @ViewBuilder func body(content: Content) -> some View {
        if enabled { content.searchable(text: $text, prompt: "Search your items") }
        else { content }
    }
}
