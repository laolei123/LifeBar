import SwiftUI
import SwiftData

@MainActor
struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(filter: TrackedItem.activePredicate, sort: \TrackedItem.name) private var items: [TrackedItem]
    @Query private var householdWorkspaces: [HouseholdWorkspace]
    @State private var name = ""
    @State private var section = HomeSection.shopping
    @State private var settings = false
    @State private var themes = ThemeManager()
    @State private var editor: EditorSession?
    @State private var commandSheet = false
    @State private var lifecycleCommandSheet = false
    @State private var householdEditor: HouseholdEntryDraft?
    @State private var error: String?
    @State private var notice: String?
    @State private var feedback = 0
    @State private var locationFilter = ""
    @State private var importPresented = false
    @State private var incomingFile: URL?
    @AppStorage("mvp.haptics") private var haptics = true
    private var shopping: ShoppingListProjection? { ShoppingListProjection.read(householdWorkspaces.first?.payload) }
    private var service: MVPItemService { MVPItemService(container: context.container) }

    var body: some View {
        NavigationStack {
            TabView(selection: $section) {
                List {
                    if let list = shopping {
                        WebListSharingView(listID: list.id, compact: true).id(list.id)
                        Section {
                            HStack {
                                TextField("Add to your list", text: $name).submitLabel(.done).onSubmit(saveName)
                                Button(action: saveName) { Image(systemName: "plus.circle.fill").font(.title2) }
                                    .accessibilityLabel("Add shopping item")
                                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !list.canEdit)
                            }
                            ForEach(list.rows) { row in
                                HStack(alignment: .center, spacing: 12) {
                                    Button { householdAction(["kind": "CHECK_LIST", "listID": list.id, "targetID": row.id], revision: list.revision) } label: {
                                        Image(systemName: "circle").font(.title2).frame(minWidth: 44, minHeight: 44)
                                    }.buttonStyle(.borderless).accessibilityLabel("Check off \(row.name)").disabled(!list.canEdit)
                                    Button { householdEditor = HouseholdEntryDraft(list: list, row: row) } label: { entryLabel(row).frame(maxWidth: .infinity, alignment: .leading) }
                                        .buttonStyle(.plain).disabled(!list.canEdit)
                                }
                                .swipeActions {
                                    if list.canEdit { Button("Delete", role: .destructive) { removeEntry(row, from: list) }; Button("Edit") { householdEditor = HouseholdEntryDraft(list: list, row: row) } }
                                }
                            }
                            if list.rows.isEmpty { Text("Your list is clear. Add something above, speak, or import a photo.").foregroundStyle(.secondary) }
                        } header: { Text(list.title) }
                        if !list.completed.isEmpty {
                            DisclosureGroup("Checked off (\(list.completed.count))") {
                                ForEach(list.completed) { row in
                                    Button { householdAction(["kind": "UNCHECK_LIST", "listID": list.id, "targetID": row.id], revision: list.revision) } label: {
                                        Label { entryLabel(row) } icon: { Image(systemName: "checkmark.circle.fill") }
                                    }.buttonStyle(.plain).disabled(!list.canEdit).accessibilityHint("Return to shopping list")
                                }
                                Text("Checked off only. No purchase or stock is assumed.").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Section {
                            NavigationLink("Lists", systemImage: "list.bullet") { ShoppingListsView() }
                            NavigationLink("Share or print", systemImage: "square.and.arrow.up") { ListSharingView(listID: list.id) }
                            NavigationLink("Suggestions", systemImage: "sparkles") { ShoppingSuggestionsView() }
                        }
                    } else { Text("Shopping data needs review. Your saved records are preserved.").foregroundStyle(.secondary) }
                }
                .tabItem { Label("Shopping", systemImage: "checklist") }.tag(HomeSection.shopping)
                List {
                    Section { Button("Add inventory or a LifeBar", systemImage: "plus") { prepareEditor(nil) } }
                Section("Find inventory") {
                    TextField("Storage location (leave blank for all)", text: $locationFilter)
                }
                Section("Inventory without a LifeBar") {
                    ForEach(items.filter { $0.lifeBarType == nil && matchesLocation($0) }) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) { Button(item.name) { editStock(item) }.foregroundStyle(.primary); Text(stockEvidence(item)).font(.caption).foregroundStyle(.secondary) }
                            Spacer()
                            Button("Complete", systemImage: "checkmark.circle") {
                                perform("Completed.") { try service.complete(item.id) }
                            }.buttonStyle(.borderless)
                        }
                        .contextMenu {
                            Button("Edit inventory") { editStock(item) }
                            Button("Edit / add a LifeBar") { prepareEditor(ItemSnapshot(item)) }
                            Button("Opened today") { perform("Opening date saved.") { try service.open(item.id) } }
                            Button("Still here") { perform("Presence confirmed.") { try service.stillHere(item.id) } }
                            Button("Complete routine / reset") { perform("Routine completed.") { try service.reset(item.id) } }
                            Button("Delete", role: .destructive) { removeInventory(item.id) }
                        }
                    }
                }
                Section("Your LifeBars") {
                    TimelineView(.periodic(from: .now, by: 60)) { timeline in
                        ForEach(items.filter { $0.lifeBarType != nil && matchesLocation($0) }) { item in
                            HStack(alignment: .top, spacing: 12) {
                                VStack(alignment: .leading, spacing: 8) {
                                    Button(item.name) { prepareEditor(ItemSnapshot(item)) }
                                        .font(.headline).foregroundStyle(.primary).buttonStyle(.plain)
                                    TimeLifeBar(assessment: assessment(item, at: timeline.date), theme: themes.selected)
                                    Text(stockEvidence(item)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                Button {
                                    if item.lifeBarType == .cycle {
                                        perform("Routine completed.") { try service.reset(item.id) }
                                    } else {
                                        perform("Completed. One less thing to remember.") { try service.complete(item.id) }
                                    }
                                } label: { Image(systemName: "checkmark.circle").font(.title2) }
                                .buttonStyle(.borderless).accessibilityLabel("Complete \(item.name)")
                            }
                            .padding(.vertical, 8)
                            .contextMenu {
                                Button("Edit inventory") { editStock(item) }
                                Button("Edit LifeBar") { prepareEditor(ItemSnapshot(item)) }
                                Button("Opened today") { perform("Opening date saved.") { try service.open(item.id) } }
                                Button("Still here") { perform("Presence confirmed. Dates preserved.") { try service.stillHere(item.id) } }
                                Button("Delete", role: .destructive) { removeInventory(item.id) }
                                if item.lifeBarType == .cycle || item.lifeBarType == .consumption || item.lifeBarType == .usage || item.lifeBarType == nil {
                                    Button("Complete routine / reset") { perform("Routine completed.") { try service.reset(item.id) } }
                                }
                            }
                        }
                    }
                }

                }
                .tabItem { Label("At home", systemImage: "house") }.tag(HomeSection.inventory)
                PurchaseHistoryView()
                    .tabItem { Label("Purchases", systemImage: "clock") }.tag(HomeSection.purchases)
            }
            .fontDesign(themes.selected == .pixel ? .monospaced : .default)
            .tint(accent)
            .navigationTitle(section.title)
            .toolbar {
                Menu {
                    Button("Settings", systemImage: "gearshape") { settings = true }
                    Button("Import photo, receipt or text", systemImage: "camera") { incomingFile = nil; importPresented = true }
                } label: { Image(systemName: "ellipsis.circle").accessibilityLabel("More options") }
                Button("Undo", systemImage: "arrow.uturn.backward", action: undo)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    if let notice {
                        HStack {
                            Text(notice).font(.subheadline)
                            Spacer()
                            Button("Undo") { undo() }
                            Button { self.notice = nil } label: { Image(systemName: "xmark") }.accessibilityLabel("Dismiss result")
                        }.padding(.horizontal)
                    }
                    HStack(spacing: 12) {
                        Button { incomingFile = nil; importPresented = true } label: { Image(systemName: "camera").font(.title2).frame(minWidth: 44, minHeight: 44) }.accessibilityLabel("Import photo, receipt or text")
                        Button { commandSheet = true } label: {
                            Label(Config.householdVoiceEnabled ? "Speak to LifeBar" : "Say or type an update", systemImage: "mic.fill")
                                .font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                        }.buttonStyle(.borderedProminent)
                    }.padding(.horizontal)
                }.padding(.vertical, 8).background(.regularMaterial)
            }
            .sensoryFeedback(.success, trigger: feedback)
            .onOpenURL { url in
                if url.isFileURL { incomingFile = url; importPresented = true }
                else if url.scheme == "lifebar", url.host == "item", let id = UUID(uuidString: url.lastPathComponent), let item = items.first(where: { $0.id == id }) { section = .inventory; prepareEditor(ItemSnapshot(item)) }
            }
            .task { await refreshSystemSurfaces() }
            .onChange(of: surfaceFingerprint) { _, _ in Task { await refreshSystemSurfaces() } }
            .onChange(of: scenePhase) { _, value in if value == .active { Task { await refreshSystemSurfaces() } } }
            .sheet(isPresented: $settings) {
                NavigationStack {
                    Form {
                        Section("Appearance") {
                            Picker("Theme", selection: $themes.selected) { ForEach(LifeBarTheme.allCases) { Text($0.title).tag($0) } }
                            Toggle("Haptics", isOn: $haptics)
                        }
                        NavigationLink("Reminder settings") { ReminderSettingsView() }
                        NavigationLink("Free and Pro") { SubscriptionView() }
                        if Config.householdVoiceEnabled { Button("Local quick update") { settings = false; lifecycleCommandSheet = true } }
                    }.navigationTitle("Settings").toolbar { Button("Done") { settings = false } }
                }.tint(accent)
            }
            .sheet(isPresented: $importPresented) { CaptureImportView(incomingURL: incomingFile) }
            .sheet(isPresented: $commandSheet) {
                Group {
                    if Config.householdVoiceEnabled { HouseholdVoiceSheet { notice = "Household update handled." } }
                    else { QuickCommandSheet { notice = "Changes saved. Undo is available." } }
                }.tint(accent).fontDesign(themes.selected == .pixel ? .monospaced : .default)
            }
            .sheet(isPresented: $lifecycleCommandSheet) { QuickCommandSheet { notice = "Changes saved. Undo is available." } }
            .sheet(item: $householdEditor) { draft in
                HouseholdEntryEditor(draft: draft) { updated in
                    let operations = ItemOperations(container: context.container)
                    notice = try operations.executeHousehold(text: "", requestID: updated.id,
                        commands: [updated.command()], expectedRevision: updated.revision)
                }.tint(accent).fontDesign(themes.selected == .pixel ? .monospaced : .default)
            }
            .sheet(item: $editor) { session in
                ManualItemEditor(draft: session.draft, isNew: session.isNew) { draft in
                    let snapshot = try draft.snapshot()
                    if session.isNew { try service.add(snapshot) } else { try service.update(snapshot) }
                    notice = "Saved."
                }.tint(accent).fontDesign(themes.selected == .pixel ? .monospaced : .default)
            }
            .alert("Could not save this change", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "Your items are preserved. Try again.") }
        }
    }
    private var surfaceFingerprint: String { themes.selected.rawValue + items.map { $0.id.uuidString + $0.name + ($0.lifecycleData?.base64EncodedString() ?? "") + $0.statusRaw }.joined(separator: "|") }
    private func refreshSystemSurfaces() async {
        do { try await SystemSurfaces.shared.refresh(items: items.map(ItemSnapshot.init), theme: themes.selected.rawValue) }
        catch { /* Core saved data remains usable if optional system surfaces are unavailable. */ }
    }
    private func stockEvidence(_ item: TrackedItem) -> String {
        do {
            let data = try item.householdData.map(HouseholdVoiceRuntime.object) ?? [:]
            return (data["confirmedAt"] as? String).map { "Last confirmed " + $0 } ?? "Current stock unconfirmed"
        } catch { return "Stock evidence needs review" }
    }
    private func matchesLocation(_ item: TrackedItem) -> Bool {
        guard !locationFilter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return true }
        do { return try HouseholdEntryDraft(inventory: ItemSnapshot(item), list: shopping ?? emptyShopping()).location.localizedCaseInsensitiveContains(locationFilter) }
        catch { return false }
    }
    private func emptyShopping() -> ShoppingListProjection {
        ShoppingListProjection(id: "groceries", title: "Shopping list", revision: 0, canEdit: true, rows: [], purchases: [])
    }
    private func editStock(_ item: TrackedItem) {
        do { guard let list = shopping else { throw ItemOperations.Failure.invalidInput }; householdEditor = try HouseholdEntryDraft(inventory: ItemSnapshot(item), list: list) }
        catch { self.error = error.localizedDescription }
    }
    private func entryLabel(_ row: ShoppingListProjection.Row) -> some View {
        VStack(alignment: .leading) {
            Text(row.name)
            if !row.details.isEmpty { Text(row.details).font(.caption).foregroundStyle(.secondary) }
        }
    }
    private func removeInventory(_ id: UUID) {
        perform("Removed. You can undo this change.") { try ItemOperations(container: context.container).execute(.discard(id)) }
    }
    private func removeEntry(_ row: ShoppingListProjection.Row, from list: ShoppingListProjection) {
        householdAction(["kind": "REMOVE", "targetID": row.id, "listID": list.id], revision: list.revision)
    }
    private func householdAction(_ command: [String: Any], revision: Int) {
        do {
            notice = try ItemOperations(container: context.container).executeHousehold(text: "", requestID: UUID(),
                commands: [command], expectedRevision: revision)
            if haptics { feedback += 1 }
        } catch { self.error = error.localizedDescription }
    }
    private func undo() {
        do { notice = try service.undo() ? "Undone." : "Nothing to undo." }
        catch { self.error = error.localizedDescription }
    }
    private var accent: Color {
        switch themes.selected {
        case .minimal: .teal
        case .pixel: .green
        case .bloom: .purple
        case .paws: .brown
        }
    }
    private func assessment(_ item: TrackedItem, at date: Date) -> LifecycleAssessment {
        do { return try item.assessment(at: date) }
        catch { return LifecycleAssessment(message: "Saved information needs review.") }
    }
    private func saveName() {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        do {
            guard let list = shopping, list.canEdit else { throw ItemOperations.Failure.invalidInput }
            var draft = HouseholdEntryDraft(list: list); draft.name = name
            notice = try ItemOperations(container: context.container).executeHousehold(text: "", requestID: draft.id, commands: [draft.command()], expectedRevision: list.revision)
            name = ""
        }
        catch { self.error = error.localizedDescription }
    }
    private func prepareEditor(_ item: ItemSnapshot?) {
        do { editor = EditorSession(draft: try ManualItemDraft(item: item), isNew: item == nil) }
        catch { self.error = error.localizedDescription }
    }
    private func perform(_ message: String, action: () throws -> Void) {
        do { try action(); notice = message; if haptics { feedback += 1 } }
        catch { self.error = error.localizedDescription }
    }
}
private enum HomeSection: Hashable {
    case shopping, inventory, purchases
    var title: String { switch self { case .shopping: "Shopping"; case .inventory: "At home"; case .purchases: "Purchases" } }
}
private struct EditorSession: Identifiable {
    let id = UUID()
    var draft: ManualItemDraft
    var isNew: Bool
}

#Preview {
    RootView().modelContainer(SharedModelContainer.inMemory(seedSamples: true))
}
