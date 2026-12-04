import SwiftUI
import PhotosUI

@MainActor
struct CaptureScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AIEnvironment.self) private var ai
    @Environment(InventoryViewModel.self) private var inventory
    @State private var camera = CameraController()
    @State private var selection: [PhotosPickerItem] = []
    @State private var importing = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    CameraPreview(hardware: camera.hardware)
                        .frame(height: 230).clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay { if !camera.ready { Text(camera.message ?? "Preparing camera…").padding().background(.regularMaterial) } }
                        .accessibilityLabel("Live camera preview")
                    HStack {
                        Button("Capture", systemImage: "camera.fill") {
                            camera.capture { data in Task { await ai.captures.enqueue(data) } }
                        }.buttonStyle(.borderedProminent).disabled(!camera.ready)
                        Spacer()
                        PhotosPicker(selection: $selection, maxSelectionCount: 12, matching: .images) {
                            Label("Import photos", systemImage: "photo.on.rectangle")
                        }.disabled(importing || !ai.captures.ready)
                    }
                    Text(ai.quotas.summary(.vision)).font(.caption).foregroundStyle(.secondary)
                    Text("Keep shooting while saved photos process in the background. Review suggestions before adding; dates are not safety assessments.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if ai.captures.busy || importing { ProgressView(importing ? "Saving imported photos…" : "Processing saved photos…") }
                    if let message = ai.captures.message { Text(message).foregroundStyle(.orange).textSelection(.enabled) }
                    ForEach(ai.captures.drafts) { draft in draftView(draft) }
                }.padding()
            }
            .navigationTitle("Snap & review")
            .toolbar { Button("Done") { camera.stop(); dismiss() } }
            .task {
                do { await ai.captures.connect(client: try ai.client()) }
                catch { await ai.captures.connect(client: nil); ai.captures.message = error.localizedDescription }
                await camera.start()
            }
            .onDisappear { camera.stop() }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { camera.stop() }
                else { Task { await camera.start() } }
            }
            .onChange(of: selection) { _, items in
                Task {
                    importing = true
                    defer { importing = false; selection = [] }
                    for item in items {
                        do {
                            if let data = try await item.loadTransferable(type: Data.self) { await ai.captures.enqueue(data) }
                        } catch { ai.captures.message = "Import failed: \(error.localizedDescription)" }
                    }
                }
            }

        }
    }
    private func draftView(_ draft: CaptureDraft) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(draft.createdAt, format: .dateTime.hour().minute()).font(.headline)
                Spacer()
                Text(draft.status.rawValue.capitalized).font(.caption)
            }
            if let provider = draft.provider { Text("Parsed by \(provider)").font(.caption).foregroundStyle(.secondary) }
            if let message = draft.message { Text(message).font(.caption).foregroundStyle(.orange) }
            if !draft.ocrText.isEmpty {
                DisclosureGroup("Local OCR text") { Text(draft.ocrText).font(.caption).textSelection(.enabled) }
            }
            ForEach(draft.rows) { row in
                if row.committed { Label("\(inventory.undoneAIRequests.contains(row.id) ? "Undone" : "Added") \(row.source.name)", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                else {
                    ReviewRowEditor(row: row, duplicate: isDuplicate(row)) {
                        updated in Task { await ai.captures.update(updated, draftID: draft.id) }
                    }.id(row.id).disabled(draft.status == .processing || draft.status == .queued)
                }
            }
            if draft.status == .review || draft.status == .failed {
                Button("Add a review row") { Task { await ai.captures.addManualRow(draft.id) } }
                Button("Confirm All", systemImage: "checkmark.circle") { Task { await ai.captures.confirm(draft.id, inventory: inventory) } }
                    .buttonStyle(.borderedProminent).disabled(draft.rows.filter { !$0.committed }.isEmpty || !draft.rows.filter { !$0.committed }.allSatisfy(\.isValid))
                Button("Retry cloud parsing") { Task { await ai.captures.retry(draft.id) } }
                    .disabled(draft.rows.contains(where: \.committed))
            }
            Button("Remove local draft", role: .destructive) { Task { await ai.captures.remove(draft.id) } }
                .disabled(draft.status == .processing)
        }.padding(.vertical, 12).disabled(ai.captures.committing.contains(draft.id))
    }
    private func isDuplicate(_ row: ReviewItem) -> Bool {
        inventory.items.contains { $0.status == .active && $0.name.localizedCaseInsensitiveCompare(row.source.name) == .orderedSame } ||
        ai.captures.drafts.flatMap(\.rows).contains { $0.id != row.id && !$0.committed && $0.source.name.localizedCaseInsensitiveCompare(row.source.name) == .orderedSame }
    }

}
