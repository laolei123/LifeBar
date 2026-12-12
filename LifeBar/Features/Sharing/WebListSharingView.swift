import SwiftUI
import SwiftData

private struct SharedListConnection: Codable {
    var id: String
    var readToken: String
    var editToken: String
    var revision: Int
    var baseDocument: Data
}
@MainActor
struct WebListSharingView: View {
    @Environment(\.modelContext) private var context
    let listID: String
    @State private var connection: SharedListConnection?
    @State private var activity: ExportActivity?
    @State private var message: String?
    @State private var busy = false
    @State private var remote: [String: Any]?
    @State private var expectedRevision: Int?
    @State private var replaceConfirmation = false
    @State private var bulkConfirmation = false
    var body: some View {
        List {
            Text("Basic sharing is Free. Anyone with the edit link can change this list; the read-only link cannot edit. Links contain only the selected shopping list, never inventory or purchase history.")
                .font(.footnote)
            if connection == nil { Button("Create shared list") { Task { await create() } }.disabled(busy) }
            else {
                Button("Share read-only link") { share(edit: false) }
                Button("Share editable link") { share(edit: true) }
                Button("Publish local changes") { preparePublish() }.disabled(busy)
                Button("Refresh from web") { Task { await refresh() } }.disabled(busy)
                Button("Revoke both links", role: .destructive) { Task { await revoke() } }.disabled(busy)
                Text("Local edits stay available offline. Publish and refresh explicitly; a conflict never silently overwrites another person's changes.").font(.footnote)
            }
            if let message { Text(message) }
            if busy { ProgressView() }
        }
        .navigationTitle("Editable web sharing")
        .task {
            do { if let raw = try SecureStore.read(key), let data = Data(base64Encoded: raw) { connection = try JSONDecoder().decode(SharedListConnection.self, from: data) } }
            catch { message = error.localizedDescription }
        }
        .sheet(item: $activity) { ExportActivitySheet(items: $0.items) }
        .confirmationDialog("Publish the removal of multiple items from this shared list?", isPresented: $bulkConfirmation) {
            Button("Publish these removals", role: .destructive) { Task { await publish(confirmedBulk: true) } }
            Button("Cancel", role: .cancel) { }
        }
        .confirmationDialog("Replace this local list with the web version? Your local changes will remain in Undo.", isPresented: $replaceConfirmation) {
            Button("Replace local list", role: .destructive) { applyRemote() }
            Button("Cancel", role: .cancel) { remote = nil }
        }
    }
    private var key: String { "sharedList." + listID }
    private var operations: ItemOperations { ItemOperations(container: context.container) }
    private func origin() throws -> URL {
        guard let raw = UserDefaults.appGroup.string(forKey: "voice.workerOrigin") ?? Bundle.main.object(forInfoDictionaryKey: "LifeBarWorkerOrigin") as? String, let url = URL(string: raw), url.scheme == "https", url.host != nil,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil, url.path.isEmpty || url.path == "/" else { throw AIClientError.configuration }
        return url
    }
    private func currentDocument() throws -> [String: Any] { try operations.householdReport("sharedList", arguments: [listID]) }
    private func persist(_ value: SharedListConnection) throws {
        try SecureStore.write(JSONEncoder().encode(value).base64EncodedString(), key: key); connection = value
    }
    private func create() async {
        guard !busy else { return }; busy = true; defer { busy = false }
        do {
            let document = try currentDocument(), data = try HouseholdVoiceRuntime.data(document)
            let response = try await VoiceLLMClient.configured().serviceRequest(path: "/v2/shared-lists", body: data)
            let body = try HouseholdVoiceRuntime.object(response)
            guard let id = body["id"] as? String, UUID(uuidString: id) != nil, let read = body["readToken"] as? String, let edit = body["editToken"] as? String,
                  read.count == 64, edit.count == 64, let revision = body["revision"] as? Int else { throw AIClientError.invalidResponse }
            try persist(SharedListConnection(id: id, readToken: read, editToken: edit, revision: revision, baseDocument: data))
            message = "Shared list created. Choose the access link you want to share."
        } catch { message = error.localizedDescription }
    }
    private func share(edit: Bool) {
        do {
            guard let connection else { return }
            var components = URLComponents(url: try origin().appendingPathComponent("s/" + connection.id), resolvingAgainstBaseURL: false)
            components?.fragment = "token=" + (edit ? connection.editToken : connection.readToken)
            guard let url = components?.url else { throw AIClientError.configuration }
            activity = ExportActivity(items: [url])
        } catch { message = error.localizedDescription }
    }
    private func request(_ method: String, document: [String: Any]? = nil, confirmedBulk: Bool = false) async throws -> [String: Any] {
        guard let connection else { throw AIClientError.configuration }
        var request = URLRequest(url: try origin().appendingPathComponent("v2/shared-lists/" + connection.id))
        request.httpMethod = method; request.timeoutInterval = 25
        request.setValue("Bearer " + connection.editToken, forHTTPHeaderField: "Authorization")
        if let document {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try HouseholdVoiceRuntime.data(["revision": connection.revision, "document": document, "confirmedBulkRemoval": confirmedBulk])
        }
        let (bytes, response) = try await URLSession.shared.bytes(for: request, delegate: NoRedirects())
        guard let response = response as? HTTPURLResponse else { throw AIClientError.invalidResponse }
        var data = Data(); for try await byte in bytes { guard data.count < 128 * 1024 else { throw AIClientError.invalidResponse }; data.append(byte) }
        guard (200...299).contains(response.statusCode) else { throw AIClientError.authentication("Sharing request failed (HTTP \(response.statusCode)). Your local data is unchanged. Refresh before retrying a conflict.") }
        return try HouseholdVoiceRuntime.object(data)
    }
    private func preparePublish() {
        do {
            guard let connection else { return }
            let base = try HouseholdVoiceRuntime.object(connection.baseDocument), current = try currentDocument()
            let old = base["items"] as? [[String: Any]] ?? [], latest = current["items"] as? [[String: Any]] ?? []
            let ids = Set(latest.compactMap { $0["id"] as? String })
            if old.filter({ !ids.contains($0["id"] as? String ?? "") }).count > 1 { bulkConfirmation = true }
            else { Task { await publish() } }
        } catch { message = error.localizedDescription }
    }
    private func publish(confirmedBulk: Bool = false) async {
        guard !busy else { return }; busy = true; defer { busy = false }
        do {
            let document = try currentDocument(), response = try await request("PUT", document: document, confirmedBulk: confirmedBulk)
            guard var link = connection, let revision = response["revision"] as? Int else { throw AIClientError.invalidResponse }
            link.revision = revision; link.baseDocument = try HouseholdVoiceRuntime.data(document); try persist(link)
            message = "Local list published."
        } catch { message = error.localizedDescription }
    }
    private func refresh() async {
        guard !busy else { return }; busy = true; defer { busy = false }
        do {
            let before = try currentDocument(), state = try operations.householdState()
            let response = try await request("GET")
            remote = response; expectedRevision = state["revision"] as? Int
            if try HouseholdVoiceRuntime.data(before) != connection?.baseDocument { replaceConfirmation = true }
            else { applyRemote() }
        } catch { message = error.localizedDescription }
    }
    private func applyRemote() {
        do {
            guard let remote, let title = remote["title"] as? String, let items = remote["items"] as? [[String: Any]],
                  let revision = remote["revision"] as? Int, var link = connection else { throw AIClientError.invalidResponse }
            _ = try operations.executeHousehold(text: "", requestID: UUID(), commands: [["kind": "SYNC_LIST", "listID": listID, "title": title, "items": items]], expectedRevision: expectedRevision)
            link.revision = revision; link.baseDocument = try HouseholdVoiceRuntime.data(["title": title, "items": items]); try persist(link)
            self.remote = nil; message = "Web changes applied. Native Undo is available."
        } catch { message = error.localizedDescription }
    }
    private func revoke() async {
        guard !busy, let connection else { return }; busy = true; defer { busy = false }
        do {
            _ = try await VoiceLLMClient.configured().serviceRequest(path: "/v2/shared-lists/" + connection.id + "/revoke", body: Data("{}".utf8))
            try SecureStore.delete(key); self.connection = nil; message = "Both links revoked. Downloaded copies cannot be recalled."
        } catch { message = error.localizedDescription }
    }
}
