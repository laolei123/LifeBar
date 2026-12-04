import SwiftUI
import SwiftData

@MainActor
struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var theme = ThemeManager()
    @State private var store = InventoryViewModel()
    @State private var ai = AIEnvironment()
    @State private var route: SheetRoute?
    private let seedOnLaunch: Bool

    init(seedOnLaunch: Bool = true) { self.seedOnLaunch = seedOnLaunch }

    enum SheetRoute: Identifiable {
        case manual, presets, settings, checkIn, camera, voice, edit(ItemSnapshot)
        var id: String {
            switch self {
            case .manual: "manual"
            case .presets: "presets"
            case .settings: "settings"
            case .checkIn: "checkIn"
            case .camera: "camera"
            case .voice: "voice"
            case .edit(let item): item.id.uuidString
            }
        }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            TabView {
                InventoryScreen(today: true, now: timeline.date, route: $route)
                    .tabItem { Label("Today", systemImage: "sun.max.fill") }
                InventoryScreen(today: false, now: timeline.date, route: $route)
                    .tabItem { Label("My Items", systemImage: "shippingbox.fill") }
                HistoryScreen(now: timeline.date)
                    .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
            }
        }
        .font(theme.textFont)
        .fontDesign(theme.isPixel ? .monospaced : .default)
        .tint(theme.accent)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                UndoNotice()
                HStack {
                    quickButton("Add", icon: "plus.circle.fill", route: .manual)
                    Spacer()
                    quickButton("Presets", icon: "square.grid.2x2", route: .presets)
                    Spacer()
                    quickButton("Snap", icon: "camera", route: .camera)
                    Spacer()
                    quickButton("Say", icon: "mic", route: .voice)
                }
                .padding(.horizontal, 24).padding(.vertical, 10).background(.bar)
            }
        }
        .sheet(item: $route) { selection in
            Group {
                switch selection {
                case .manual: ItemEditor()
                case .edit(let item): ItemEditor(item: item)
                case .presets: PresetScreen()
                case .settings: SettingsScreen()
                case .checkIn: CheckInScreen()
                case .camera: CaptureScreen()
                case .voice: VoiceScreen()
                }
            }
            .font(theme.textFont).fontDesign(theme.isPixel ? .monospaced : .default).tint(theme.accent)
            .alert("Could not complete action", isPresented: Binding(
                get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } }
            ), actions: { Button("OK") { store.errorMessage = nil } },
               message: { Text(store.errorMessage ?? "Please try again.") })
            .safeAreaInset(edge: .bottom) { UndoNotice() }
            .environment(theme).environment(store).environment(ai)
        }
        .environment(theme).environment(store).environment(ai)
        .task { store.connect(to: context.container, seed: seedOnLaunch) }
        .onChange(of: scenePhase) { _, phase in if phase == .active { store.reload() } }
        .alert("Could not complete action", isPresented: Binding(
            get: { route == nil && store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } }
        ), actions: { Button("OK") { store.errorMessage = nil } },
           message: { Text(store.errorMessage ?? "Please try again.") })
    }

    private func quickButton(_ title: String, icon: String, route selection: SheetRoute) -> some View {
        Button { route = selection } label: {
            VStack(spacing: 3) { Image(systemName: icon); Text(title).font(.caption) }
        }.accessibilityLabel(title)
    }
}

#Preview("Phase 2") {
    RootView(seedOnLaunch: false)
        .modelContainer(SharedModelContainer.inMemory(seedSamples: true))
}
