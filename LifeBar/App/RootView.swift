import SwiftUI
import SwiftData

@MainActor
struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(filter: TrackedItem.activePredicate, sort: \TrackedItem.name) private var items: [TrackedItem]
    @Query private var householdWorkspaces: [HouseholdWorkspace]
    @State private var name = ""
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
            List {
                Section {
                    HStack {
                        TextField("What would you like to remember?", text: $name)
                            .submitLabel(.done).onSubmit(saveName)
                        Button("Save", action: saveName)
                            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    Button(Config.householdVoiceEnabled ? "Talk to your household assistant" : "Say or type a quick update", systemImage: "mic") { commandSheet = true }
                    if Config.householdVoiceEnabled { Button("Review lifecycle commands") { lifecycleCommandSheet = true } }
                    Button("Import photo, receipt or text", systemImage: "camera") { incomingFile = nil; importPresented = true }
                    NavigationLink("Purchase history and recorded spending") { PurchaseHistoryView() }
                    NavigationLink("Free and Pro") { SubscriptionView() }
                    NavigationLink("Manage shopping lists") { ShoppingListsView() }
                    NavigationLink("Reminder settings") { ReminderSettingsView() }
                    Button("Add with a date") { prepareEditor(nil) }
                } footer: { Text("A name is enough. Everything else can wait.") }
                if items.isEmpty, shopping?.rows.isEmpty ?? true, shopping?.purchases.isEmpty ?? true {
                    ContentUnavailableView("A little less to remember", systemImage: "sparkles",
                        description: Text("Save something here. Your LifeBars will keep the timing in view."))
                }
                if let list = shopping {
                    Section(list.title) {
                        NavigationLink("Share, download or print") { ListSharingView(listID: list.id) }
                        NavigationLink("Shopping suggestions") { ShoppingSuggestionsView() }
                        ForEach(list.rows) { row in
                            HStack {
                                Button { householdEditor = HouseholdEntryDraft(list: list, row: row) } label: {
                                    entryLabel(row)
                                }.buttonStyle(.plain).disabled(!list.canEdit)
                                Spacer()
                                Button("Check off", systemImage: "checkmark.circle") {
                                    householdAction(["kind": "CHECK_LIST", "listID": list.id, "targetID": row.id], revision: list.revision)
                                }.buttonStyle(.borderless).disabled(!list.canEdit)
                            }
                            .swipeActions {
                                if list.canEdit {
                                    Button("Delete", role: .destructive) { removeEntry(row, from: list) }
                                    Button("Edit") { householdEditor = HouseholdEntryDraft(list: list, row: row) }
                                }
                            }
                        }
                        if list.canEdit {
                            Button("Add shopping item", systemImage: "plus") { householdEditor = HouseholdEntryDraft(list: list) }
                        }
                    }
                    if !list.completed.isEmpty {
                        Section("Checked off — no purchase assumed") {
                            ForEach(list.completed) { row in
                                HStack { entryLabel(row); Spacer(); Button("Return to list") { householdAction(["kind": "UNCHECK_LIST", "listID": list.id, "targetID": row.id], revision: list.revision) }.disabled(!list.canEdit) }
                            }
                        }
                    }
                    Section {
                        ForEach(list.purchases) { row in
                            Button { householdEditor = HouseholdEntryDraft(list: list, row: row, isPurchase: true) } label: {
                                entryLabel(row)
                            }.buttonStyle(.plain).disabled(!list.canEdit)
                            .swipeActions {
                                if list.canEdit {
                                    Button("Delete", role: .destructive) { removeEntry(row, from: list) }
                                    Button("Edit") { householdEditor = HouseholdEntryDraft(list: list, row: row, isPurchase: true) }
                                }
                            }
                        }
                        if list.canEdit {
                            Button("Record purchase", systemImage: "plus") { householdEditor = HouseholdEntryDraft(list: list, isPurchase: true) }
                        }
                    } header: { Text("Purchases") } footer: { Text("Purchase history does not confirm current stock or start a LifeBar.") }
                } else {
                    Text("Shopping data needs review. Your saved records are preserved.").foregroundStyle(.secondary)
                }
                Section("Find inventory") {
                    TextField("Storage location (leave blank for all)", text: $locationFilter)
                }
                Section("Inventory without a LifeBar") {
                    ForEach(items.filter { $0.lifeBarType == nil && matchesLocation($0) }) { item in
                        HStack {
                            Button(item.name) { editStock(item) }.foregroundStyle(.primary)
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
            .fontDesign(themes.selected == .pixel ? .monospaced : .default)
            .tint(accent)
            .navigationTitle("LifeBar")
            .toolbar {
                Menu {
                    Picker("Theme", selection: $themes.selected) {
                        ForEach(LifeBarTheme.allCases) { Text($0.title).tag($0) }
                    }
                    Toggle("Haptics", isOn: $haptics)
                } label: { Label("Appearance", systemImage: "paintpalette") }
                Button("Undo", systemImage: "arrow.uturn.backward", action: undo)
            }
            .safeAreaInset(edge: .bottom) {
                if let notice {
                    HStack {
                        Text(notice).font(.subheadline)
                        Spacer()
                        Button("Undo") { undo() }
                        Button("Dismiss") { self.notice = nil }
                    }.padding().background(.regularMaterial)
                }
            }
            .sensoryFeedback(.success, trigger: feedback)
            .onOpenURL { url in
                if url.isFileURL { incomingFile = url; importPresented = true }
                else if url.scheme == "lifebar", url.host == "item", let id = UUID(uuidString: url.lastPathComponent), let item = items.first(where: { $0.id == id }) { prepareEditor(ItemSnapshot(item)) }
            }
            .task { await refreshSystemSurfaces() }
            .onChange(of: surfaceFingerprint) { _, _ in Task { await refreshSystemSurfaces() } }
            .onChange(of: scenePhase) { _, value in if value == .active { Task { await refreshSystemSurfaces() } } }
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
        do { try service.add(ItemSnapshot(TrackedItem(name: name))); name = ""; notice = "Saved." }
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
private struct EditorSession: Identifiable {
    let id = UUID()
    var draft: ManualItemDraft
    var isNew: Bool
}

#Preview {
    RootView().modelContainer(SharedModelContainer.inMemory(seedSamples: true))
}
