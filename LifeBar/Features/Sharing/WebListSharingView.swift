import SwiftUI
import SwiftData

private struct SharedListConnection: Codable {
    var id: String
    var readToken: String
    var editToken: String
    var revision: Int
    var baseDocument: Data
}
private enum SharedListFailure: LocalizedError {
    case conflict, revoked, unavailable
    var errorDescription: String? {
        switch self {
        case .conflict: "This list changed on the web. Choose which version to keep."
        case .revoked: "This link is no longer available. Local items are kept."
        case .unavailable: "Sharing is unavailable. Your local items are kept; try again later."
        }
    }
}
@MainActor
struct WebListSharingView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query private var workspaces: [HouseholdWorkspace]
    let listID: String
    var compact = false
    @State private var connection: SharedListConnection?
    @State private var activity: ExportActivity?
    @State private var message: String?
    @State private var busy = false
    @State private var failures = 0
    @State private var unavailable = false
    @State private var remote: [String: Any]?
    @State private var expectedRevision: Int?
    @State private var conflict = false
    @State private var bulkConfirmation = false
    @State private var pendingDocument: Data?
    @State private var debounce: Task<Void, Never>?
    // The compact shopping surface and management screen share the same existing connection.
    private static var running = Set<String>()
    var body: some View {
        Group {
            if compact {
                if connection != nil {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(message ?? "Shared list", systemImage: failures > 0 ? "wifi.exclamationmark" : "person.2")
                            .font(.footnote).foregroundStyle(.secondary)
                        if conflict { Button("Resolve shared changes") { conflictDialog = true } }
                        else if failures > 0 { Button("Retry sync") { retry() } }
                    }
                }
            } else {
                List {
                    Text("Basic sharing is Free. The edit link can change this list; the read-only link cannot. Only the selected list is shared.").font(.footnote)
                    if connection == nil { Button("Create shared list") { Task { await create() } }.disabled(busy) }
                    else {
                        Button("Share read-only link") { share(edit: false) }
                        Button("Share editable link") { share(edit: true) }
                        Button(conflict ? "Resolve shared changes" : "Sync now") { if conflict { conflictDialog = true } else { retry() } }.disabled(busy)
                        Button("Revoke both links", role: .destructive) { revokeConfirmation = true }.disabled(busy)
                        Text("Changes sync automatically while this list is open. Offline edits stay here. Conflicting edits need your choice; no silent replacement.").font(.footnote).foregroundStyle(.secondary)
                    }
                    if let message { Text(message).font(.footnote) }
                    if busy { ProgressView("Syncing…") }
                }.navigationTitle("Share with your household")
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            failures = 0
            do { try loadConnection() } catch { message = error.localizedDescription }
            while !Task.isCancelled {
                await synchronize()
                do { try await Task.sleep(for: .seconds(failures == 0 ? 10 : failures == 1 ? 5 : failures == 2 ? 15 : 45)) }
                catch { return }
            }
        }
        .onChange(of: workspaces.first?.payload) { _, _ in
            debounce?.cancel()
            debounce = Task { do { try await Task.sleep(for: .milliseconds(600)); await synchronize() } catch { } }
        }
        .onDisappear { debounce?.cancel() }
        .sheet(item: $activity) { ExportActivitySheet(items: $0.items) }
        .confirmationDialog("Keep which version of this shopping list?", isPresented: $conflictDialog, titleVisibility: .visible) {
            Button("Use web version (local changes stay in Undo)") { applyRemote() }
            Button("Keep my version on the web") { Task { await keepLocal() } }
            Button("Decide later", role: .cancel) { }
        } message: { Text("Both copies changed. Your local edits are kept until you choose.") }
        .confirmationDialog("Publish the removal of multiple shared items?", isPresented: $bulkConfirmation, titleVisibility: .visible) {
            Button("Publish these removals", role: .destructive) { Task { await publish(confirmedBulk: true) } }
            Button("Cancel", role: .cancel) { pendingDocument = nil; failures = 3; message = "Removals kept locally. Tap Retry when you want to share them." }
        }
        .confirmationDialog("Revoke both sharing links?", isPresented: $revokeConfirmation) {
            Button("Revoke links", role: .destructive) { Task { await revoke() } }
            Button("Cancel", role: .cancel) { }
        }
    }
    @State private var conflictDialog = false
    @State private var revokeConfirmation = false
    private var key: String { "sharedList." + listID }
    private var operations: ItemOperations { ItemOperations(container: context.container) }
    private func origin() throws -> URL {
        guard let raw = UserDefaults.appGroup.string(forKey: "voice.workerOrigin") ?? Bundle.main.object(forInfoDictionaryKey: "LifeBarWorkerOrigin") as? String,
              let url = URL(string: raw), url.scheme == "https", url.host != nil, url.user == nil, url.password == nil, url.query == nil, url.fragment == nil, url.path.isEmpty || url.path == "/" else { throw AIClientError.configuration }; return url
    }
    private func currentDocument() throws -> [String: Any] { try operations.householdReport("sharedList", arguments: [listID]) }
    private func data(_ document: [String: Any]) throws -> Data {
        guard let title = document["title"] as? String, let items = document["items"] as? [[String: Any]] else { throw AIClientError.invalidResponse }
        return try HouseholdVoiceRuntime.data(["title": title, "items": items])
    }
    private func loadConnection() throws {
        if let raw = try SecureStore.read(key), let bytes = Data(base64Encoded: raw) { connection = try JSONDecoder().decode(SharedListConnection.self, from: bytes) }
        else { connection = nil }
    }
    private func persist(_ value: SharedListConnection) throws {
        try SecureStore.write(JSONEncoder().encode(value).base64EncodedString(), key: key); connection = value
    }
    private func create() async {
        guard !busy else { return }; busy = true; defer { busy = false }
        do {
            let bytes = try data(currentDocument()), response = try await VoiceLLMClient.configured().serviceRequest(path: "/v2/shared-lists", body: bytes)
            let body = try HouseholdVoiceRuntime.object(response)
            guard let id = body["id"] as? String, UUID(uuidString: id) != nil, let read = body["readToken"] as? String, let edit = body["editToken"] as? String,
                  read.count == 64, edit.count == 64, let revision = body["revision"] as? Int else { throw AIClientError.invalidResponse }
            try persist(SharedListConnection(id: id, readToken: read, editToken: edit, revision: revision, baseDocument: bytes)); failures = 0; unavailable = false
            message = "Shared. Choose a link to send; updates sync while the list is open."
        } catch { message = error.localizedDescription }
    }
    private func share(edit: Bool) {
        do {
            guard let connection else { return }
            var url = URLComponents(url: try origin().appendingPathComponent("s/" + connection.id), resolvingAgainstBaseURL: false)
            url?.fragment = "token=" + (edit ? connection.editToken : connection.readToken)
            guard let value = url?.url else { throw AIClientError.configuration }; activity = ExportActivity(items: [value])
        } catch { message = error.localizedDescription }
    }
    private func request(_ method: String, document: [String: Any]? = nil, confirmedBulk: Bool = false) async throws -> [String: Any] {
        guard let connection else { throw AIClientError.configuration }
        var request = URLRequest(url: try origin().appendingPathComponent("v2/shared-lists/" + connection.id)); request.httpMethod = method; request.timeoutInterval = 15
        request.setValue("Bearer " + connection.editToken, forHTTPHeaderField: "Authorization")
        if let document { request.setValue("application/json", forHTTPHeaderField: "Content-Type"); request.httpBody = try HouseholdVoiceRuntime.data(["revision": connection.revision, "document": document, "confirmedBulkRemoval": confirmedBulk]) }
        let (bytes, response) = try await URLSession.shared.bytes(for: request, delegate: NoRedirects())
        guard let response = response as? HTTPURLResponse else { throw AIClientError.invalidResponse }
        var result = Data(); for try await byte in bytes { guard result.count < 128 * 1024 else { throw AIClientError.invalidResponse }; result.append(byte) }
        if response.statusCode == 409 { throw SharedListFailure.conflict }
        if [401, 403, 404, 410].contains(response.statusCode) { throw SharedListFailure.revoked }
        guard (200...299).contains(response.statusCode) else { throw SharedListFailure.unavailable }
        return try HouseholdVoiceRuntime.object(result)
    }
    private func retry() { failures = 0; unavailable = false; Task { await synchronize() } }
    private func synchronize() async {
        guard scenePhase == .active, !busy, !conflict, !bulkConfirmation, !unavailable, failures < 3, Self.running.insert(key).inserted else { return }
        busy = true; defer { busy = false; Self.running.remove(key) }
        do {
            try loadConnection(); guard let link = connection else { return }
            let before = try data(currentDocument()), state = try operations.householdState(), response = try await request("GET")
            try Task.checkCancellation()
            let latest = try data(response)
            guard before == (try data(currentDocument())) else { return } // a new edit during GET waits for the next pass
            guard let revision = response["revision"] as? Int else { throw AIClientError.invalidResponse }
            if before == latest { var acknowledged = link; acknowledged.revision = revision; acknowledged.baseDocument = latest; try persist(acknowledged); failures = 0; message = "Shared list is up to date."; return }
            if before != link.baseDocument && latest != link.baseDocument {
                remote = response; expectedRevision = state["revision"] as? Int; conflict = true; message = "Both copies changed. Choose which version to keep."; return
            }
            if before == link.baseDocument {
                remote = response; expectedRevision = state["revision"] as? Int; applyRemote(); return
            }
            // GET confirmed the saved base still exists. Publish only this exact document.
            var acknowledged = link; acknowledged.revision = revision; try persist(acknowledged); pendingDocument = before
            if try removedCount(from: latest, to: before) > 1 { bulkConfirmation = true; message = "Review removal of multiple shared items."; return }
            try await put(before, confirmedBulk: false)
        } catch is CancellationError { /* A subsequent GET acknowledges a PUT even when its response was lost. */ }
        catch { handle(error) }
    }
    private func removedCount(from base: Data, to latest: Data) throws -> Int {
        let old = try HouseholdVoiceRuntime.object(base)["items"] as? [[String: Any]] ?? [], next = try HouseholdVoiceRuntime.object(latest)["items"] as? [[String: Any]] ?? []
        let ids = Set(next.compactMap { $0["id"] as? String }); return old.filter { !ids.contains($0["id"] as? String ?? "") }.count
    }
    private func put(_ document: Data, confirmedBulk: Bool) async throws {
        let response = try await request("PUT", document: HouseholdVoiceRuntime.object(document), confirmedBulk: confirmedBulk)
        guard var link = connection, let revision = response["revision"] as? Int else { throw AIClientError.invalidResponse }
        link.revision = revision; link.baseDocument = document; try persist(link); pendingDocument = nil; remote = nil; conflict = false; failures = 0; message = "Changes shared."
    }
    private func publish(confirmedBulk: Bool) async {
        guard !busy, Self.running.insert(key).inserted else { return }; busy = true; defer { busy = false; Self.running.remove(key) }
        do {
            guard let document = pendingDocument, try data(currentDocument()) == document else { message = "Your list changed. Retry sync to review the latest removals."; pendingDocument = nil; return }
            try await put(document, confirmedBulk: confirmedBulk)
        } catch { handle(error) }
    }
    private func keepLocal() async {
        guard let remote, let revision = remote["revision"] as? Int, var link = connection else { return }
        do {
            let document = try data(currentDocument()), base = try data(remote)
            link.revision = revision; link.baseDocument = base; try persist(link); pendingDocument = document
            if try removedCount(from: base, to: document) > 1 { bulkConfirmation = true }
            else { await publish(confirmedBulk: false) }
        } catch { handle(error) }
    }
    private func applyRemote() {
        do {
            guard let remote, let revision = remote["revision"] as? Int, let title = remote["title"] as? String, let items = remote["items"] as? [[String: Any]], var link = connection else { throw AIClientError.invalidResponse }
            _ = try operations.executeHousehold(text: "", requestID: UUID(), commands: [["kind": "SYNC_LIST", "listID": listID, "title": title, "items": items]], expectedRevision: expectedRevision)
            link.revision = revision; link.baseDocument = try data(remote); try persist(link); self.remote = nil; conflict = false; failures = 0; message = "Web changes received. Undo is available."
        } catch { handle(error) }
    }
    private func handle(_ error: Error) {
        if case ItemOperations.Failure.undoConflict = error { conflict = false; remote = nil; failures = 0; message = "Your local list changed while syncing. Comparing the latest copies before retrying."; return }
        if case SharedListFailure.revoked = error { unavailable = true; message = error.localizedDescription; return }
        if case SharedListFailure.conflict = error { conflict = false; remote = nil; failures = 0; message = "Another person saved first. Checking the latest version before retrying."; return }
        failures += 1; message = "Sync paused or offline. Local changes are kept. " + (failures >= 3 ? "Tap Retry when ready." : "Will retry shortly.")
    }
    private func revoke() async {
        guard !busy, let connection, Self.running.insert(key).inserted else { return }; busy = true; defer { busy = false; Self.running.remove(key) }
        do {
            _ = try await VoiceLLMClient.configured().serviceRequest(path: "/v2/shared-lists/" + connection.id + "/revoke", body: Data("{}".utf8))
            try SecureStore.delete(key); self.connection = nil; unavailable = false; message = "Links revoked. Downloaded copies cannot be recalled."
        } catch { message = error.localizedDescription }
    }
}
