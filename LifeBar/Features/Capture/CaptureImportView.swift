import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers
import CryptoKit
import PDFKit

@MainActor
struct CaptureImportView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    var incomingURL: URL? = nil
    @State private var draftID = UUID()
    @State private var pages: [InputDraftPage] = []
    @State private var text = ""
    @State private var parsedText = ""
    @State private var receipt = false
    @State private var overlap = false
    @State private var finalLineAmounts = false
    @AppStorage("capture.autoSaveClearAI") private var autoSaveClearAI = true
    @State private var merchant = ""
    @State private var currency = "USD"
    @State private var dateKnown = false
    @State private var purchaseDate = Date()
    @State private var rows: [HouseholdEntryDraft] = []
    @State private var evidence: [ImportEvidence] = []
    @State private var csv = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var camera = false
    @State private var files = false
    @State private var busy = false
    @State private var notice: String?
    @State private var error: String?
    @State private var rowEditor: HouseholdEntryDraft?
    @State private var previousRows: [HouseholdEntryDraft]?
    @State private var previousEvidence: [ImportEvidence]?
    private var directory: URL { URL.applicationSupportDirectory.appendingPathComponent("LifeBarCaptureDrafts", isDirectory: true) }
    private var store: InputDraftStore { InputDraftStore(directory: directory) }
    private var operations: ItemOperations { ItemOperations(container: context.container) }
    var body: some View {
        NavigationStack {
            Form {
                Section("Import one document") {
                    Toggle("This is a purchase receipt", isOn: $receipt)
                    HStack {
                        Button("Camera", systemImage: "camera") { camera = true }
                        PhotosPicker(selection: $photos, maxSelectionCount: 20, matching: .images) { Label("Photos", systemImage: "photo") }
                        Button("Files", systemImage: "doc") { files = true }
                    }.disabled(busy)
                    PasteButton(payloadType: String.self) { values in text += (text.isEmpty ? "" : "\n") + values.joined(separator: "\n") }
                    TextEditor(text: $text).frame(minHeight: 120).accessibilityLabel("Editable source text")
                    if !pages.isEmpty { Text("\(pages.count) pages/images retained locally. Original OCR text stays available.").font(.caption) }
                    if pages.count > 1 { Toggle("Remove identical overlapping page boundaries", isOn: $overlap) }
                    Button("Read editable rows") { parse() }.disabled(busy || text.isEmpty && pages.isEmpty)
                    if Config.householdVoiceEnabled && !pages.isEmpty { Toggle("Save clear, grounded AI results automatically", isOn: $autoSaveClearAI); Button("Recognize with configured AI") { Task { await recognizeOnline() } }.disabled(busy) }
                    Text("Photos and handwriting use on-device Apple Vision. Local receipt parsing is a basic draft; unreadable or ambiguous fields stay editable, not verified AI facts.").font(.footnote).foregroundStyle(.secondary)
                }
                if receipt {
                    Section("Receipt details — optional") {
                        Toggle("Printed item-line amounts are final amounts paid", isOn: $finalLineAmounts)
                    Text("Leave this off if discounts, tax, deposits or other adjustments make the item amounts uncertain. Unknown paid totals stay excluded from spending reports.").font(.footnote)
                    TextField("Store", text: $merchant)
                        Picker("Currency for visible amounts", selection: $currency) { ForEach(RecordedMoney.currencies, id: \.self) { Text($0).tag($0) } }
                        Toggle("Purchase date is known", isOn: $dateKnown)
                        if dateKnown { DatePicker("Purchased", selection: $purchaseDate, in: ...Date.now, displayedComponents: .date) }
                    }
                }
                if !rows.isEmpty {
                    Section("Editable results") {
                        if previousRows != nil { Button("Undo draft edit") { rows = previousRows ?? rows; evidence = previousEvidence ?? evidence; previousRows = nil; previousEvidence = nil; Task { await persist() } } }
                        ForEach(rows) { row in
                            Button(row.name) { rowEditor = row }
                                .swipeActions { Button("Delete", role: .destructive) { remove(row.id) } }
                        }
                        Button(receipt ? "Save purchase records" : "Add to shopping list") { save() }.disabled(busy)
                    } footer: { Text("One save and one Undo for the whole import. Purchases do not create stock or LifeBars.") }
                }
                if busy { ProgressView("Reading your document…") }
                if let notice { Text(notice).font(.footnote) }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .disabled(busy)
            .navigationTitle("Photo and text import")
            .toolbar { Button("Done") { Task { if await persist() { dismiss() } } }.disabled(busy) }
            .interactiveDismissDisabled(busy || !text.isEmpty || !pages.isEmpty || !rows.isEmpty)
            .task {
                do {
                    if let incomingURL { try await readFile(incomingURL) }
                    else if let saved = try await store.recover().first {
                        draftID = saved.id; text = saved.text; pages = saved.pages ?? []; receipt = saved.method == .receipt
                        if let data = saved.reviewData {
                            let review = try JSONDecoder().decode(ImportReview.self, from: data)
                            rows = review.rows; evidence = review.evidence; merchant = review.merchant; currency = review.currency
                            dateKnown = review.dateKnown; purchaseDate = review.purchaseDate; csv = review.csv; finalLineAmounts = review.finalAmounts ?? false
                        }
                        parsedText = text
                        notice = "Recovered your unfinished local import. Review before saving."
                    }
                } catch { self.error = error.localizedDescription }
            }
            .task(id: text) { do { try await Task.sleep(for: .milliseconds(350)); await persist() } catch { /* Newer typing cancels an obsolete draft save. */ } }
            .onChange(of: text) { _, value in if !rows.isEmpty && value != parsedText { rows = []; evidence = []; previousRows = nil; previousEvidence = nil; notice = "Source text changed. Read editable rows again before saving." } }
            .onChange(of: receipt) { _, new in if rows.contains(where: { $0.isPurchase != new }) { rows = []; evidence = [] } }
            .onChange(of: finalLineAmounts) { _, value in
                for index in rows.indices where index < evidence.count {
                    if let amount = evidence[index].lineAmountMinor {
                        let prior = RecordedMoney.editable(amount, currency: "USD")
                        if rows[index].total.isEmpty || rows[index].total == prior { rows[index].total = value ? prior : "" }
                    }
                }
            }
            .onChange(of: merchant) { old, new in for i in rows.indices where rows[i].merchant == old { rows[i].merchant = new } }
            .onChange(of: currency) { old, new in for i in rows.indices where rows[i].currency == old { rows[i].currency = new } }
            .onChange(of: dateKnown) { old, new in for i in rows.indices where rows[i].hasPurchaseDate == old { rows[i].hasPurchaseDate = new } }
            .onChange(of: purchaseDate) { old, new in for i in rows.indices where rows[i].purchaseDate == old { rows[i].purchaseDate = new } }
            .onChange(of: photos) { _, value in Task { for photo in value { do { if let data = try await photo.loadTransferable(type: Data.self) { await addImage(data) } } catch { self.error = error.localizedDescription } }; photos = [] } }
            .sheet(isPresented: $camera) { NativeCaptureSheet { data in Task { await addImage(data) } } }
            .sheet(item: $rowEditor) { row in
                HouseholdEntryEditor(draft: row) { updated in
                    guard let index = rows.firstIndex(where: { $0.id == updated.id }) else { throw ItemOperations.Failure.invalidInput }
                    _ = try updated.command(); previousRows = rows; previousEvidence = evidence; rows[index] = updated; Task { await persist() }
                }
            }
            .fileImporter(isPresented: $files, allowedContentTypes: [.plainText, .commaSeparatedText, .image, .pdf]) { result in
                Task { do { try await readFile(result.get()) } catch { self.error = error.localizedDescription } }
            }
        }
    }
    @discardableResult
    private func persist() async -> Bool {
        if text.isEmpty && pages.isEmpty && rows.isEmpty { return true }
        do { try await store.save(InputDraft(id: draftID, method: receipt ? .receipt : .list, text: text,
            imageReferences: pages.compactMap(\.imageReference), pages: pages, reviewData: try JSONEncoder().encode(ImportReview(rows: rows, evidence: evidence, merchant: merchant, currency: currency, dateKnown: dateKnown, purchaseDate: purchaseDate, csv: csv, finalAmounts: finalLineAmounts)), updatedAt: .now)); return true }
        catch { self.error = "Draft could not be saved: " + error.localizedDescription; return false }
    }
    private func addImage(_ data: Data) async {
        guard pages.count < 30 else { error = "Use at most 30 pages per document."; return }
        busy = true; defer { busy = false }
        do {
            let processed = try await ImageProcessor().process(data)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let filename = SHA256.hash(data: processed.jpeg).map { String(format: "%02x", $0) }.joined() + ".jpg"
            try processed.jpeg.write(to: directory.appendingPathComponent(filename), options: [.atomic, .completeFileProtection])
            pages.append(InputDraftPage(id: UUID(), text: processed.text, imageReference: filename))
            text = pages.map(\.text).joined(separator: "\n")
            rows = []; evidence = []; previousRows = nil; previousEvidence = nil; notice = processed.ocrWarning; await persist()
        } catch { self.error = error.localizedDescription }
    }
    private func readFile(_ url: URL) async throws {
        let scoped = url.startAccessingSecurityScopedResource(); defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 25_000_000 { throw CaptureFailure.tooLarge }
        let data = try Data(contentsOf: url)
        guard data.count <= 25_000_000 else { throw CaptureFailure.tooLarge }
        if url.pathExtension.lowercased() == "pdf" {
            guard let document = PDFDocument(data: data), document.pageCount <= 30 else { throw CaptureFailure.invalidImage }
            for index in 0..<document.pageCount {
                guard let page = document.page(at: index) else { continue }
                let image = page.thumbnail(of: CGSize(width: 1600, height: 2400), for: .mediaBox)
                if let jpeg = image.jpegData(compressionQuality: 0.85) { await addImage(jpeg) }
            }
        } else if let string = String(data: data, encoding: .utf8), !data.contains(0) {
            guard string.count <= 50000 else { throw CaptureFailure.tooLarge }; csv = url.pathExtension.lowercased() == "csv"; text += (text.isEmpty ? "" : "\n") + string; await persist()
        } else { await addImage(data) }
    }
    private func parse() {
        do {
            let state = try operations.householdState()
            guard let list = ShoppingListProjection.read(try HouseholdVoiceRuntime.data(state)) else { throw ItemOperations.Failure.invalidInput }
            let inputPages = pages.isEmpty || text != pages.map(\.text).joined(separator: "\n") ? [text] : pages.map(\.text)
            let output = try HouseholdVoiceRuntime().call("importRows", arguments: [inputPages, csv ? "csv" : receipt ? "receipt" : "list", overlap])
            previousRows = nil; previousEvidence = nil
            let values = output["rows"] as? [[String: Any]] ?? []
            evidence = values.map { ImportEvidence(lineID: $0["sourceLineID"] as? String ?? "", text: $0["sourceText"] as? String ?? "", lineAmountMinor: ($0["lineAmountMinor"] as? NSNumber)?.int64Value) }
            rows = values.map { value in
                var row = HouseholdEntryDraft(list: list, isPurchase: receipt)
                row.name = value["name"] as? String ?? ""
                row.sourceEvidence = value["sourceText"] as? String
                row.brand = value["brand"] as? String ?? ""; row.size = value["size"] as? String ?? ""
                row.unit = value["unit"] as? String ?? ""; row.location = value["location"] as? String ?? ""
                row.quantity = (value["quantity"] as? NSNumber)?.stringValue ?? ""
                row.merchant = value["merchant"] as? String ?? merchant; row.hasPurchaseDate = dateKnown; row.purchaseDate = purchaseDate
                if finalLineAmounts, let amount = value["lineAmountMinor"] as? NSNumber { row.total = RecordedMoney.editable(amount.int64Value, currency: "USD") }
                if let amount = value["totalMinor"] as? NSNumber { row.total = RecordedMoney.editable(amount.int64Value, currency: "USD") }
                row.currency = value["currency"] as? String ?? currency
                if let raw = value["purchasedAt"] as? String {
                    if let date = RecordedPurchaseDate.parse(raw) { row.hasPurchaseDate = true; row.purchaseDate = date; row.originalPurchaseDate = raw }
                }
                if let price = value["unitPriceMinor"] as? NSNumber { row.unitPrice = RecordedMoney.editable(price.int64Value, currency: row.currency) }
                return row
            }
            parsedText = text
            Task { await persist() }
            notice = "\(rows.count) editable rows. \(output["overlapRemoved"] as? Int ?? 0) overlapping lines removed by your selected option."
            if receipt && rows.isEmpty { notice = "No reliable item/amount lines found. Edit the source text or use manual purchase entry; nothing was saved." }
        } catch { self.error = error.localizedDescription }
    }
    private func recognizeOnline() async {
        guard !busy, !pages.isEmpty, pages.count <= 3 else { error = "Use up to three images per online recognition request; local OCR supports longer documents."; return }
        busy = true; defer { busy = false }
        do {
            await persist()
            let state = try operations.householdState()
            let runtime = try HouseholdVoiceRuntime()
            let instruction = receipt ? "Extract actual purchase records from my receipt images. Keep unknown facts null. Do not create inventory or LifeBars. OCR evidence:\n" : "Add visible household item names from my images to my shopping list. Keep unknown quantities/specifications null. OCR evidence:\n"
            let context = try runtime.call("buildContext", arguments: [state, String((instruction + text).prefix(16000)), UUID().uuidString.lowercased(), ISO8601DateFormatter().string(from: .now), TimeZone.current.identifier, Locale.current.identifier.replacingOccurrences(of: "_", with: "-")], namespace: "VoicePlanV2")
            let images = try pages.map { page -> [String: Any] in
                guard let filename = page.imageReference, filename.hasSuffix(".jpg"), !filename.contains("/") else { throw CaptureFailure.invalidImage }
                return ["mimeType": "image/jpeg", "imageBase64": try Data(contentsOf: directory.appendingPathComponent(filename)).base64EncodedString()]
            }
            let data = try await VoiceLLMClient.configured().plan(body: HouseholdVoiceRuntime.data(["context": context, "images": images]), capture: true)
            let response = try HouseholdVoiceRuntime.object(data)
            guard let plan = response["plan"] as? [String: Any] else { throw AIClientError.invalidResponse }
            _ = try runtime.call("validate", arguments: [plan, context], namespace: "VoicePlanV2")
            guard plan["decision"] as? String == "execute", let commands = plan["operations"] as? [[String: Any]],
                  commands.allSatisfy({ $0["kind"] as? String == (receipt ? "PURCHASE" : "ADD") }),
                  let list = ShoppingListProjection.read(try HouseholdVoiceRuntime.data(state)) else { throw AIClientError.invalidResponse }
            parsedText = text
            rows = try commands.map { command in
                guard let product = command["product"] as? [String: Any] else { throw AIClientError.invalidResponse }
                let metadata = command["purchaseData"] as? [String: Any] ?? [:]
                let projected = ShoppingListProjection.Row(id: "", product: product, purchasedAt: metadata["purchasedAt"] as? String, metadata: metadata)
                return HouseholdEntryDraft(list: list, row: projected, isPurchase: receipt, newRecord: true)
            }
            evidence = commands.enumerated().map { ImportEvidence(lineID: String($0.offset), text: $0.element["evidenceText"] as? String ?? "") }
            notice = "AI results are editable drafts. No household operation has run yet."; await persist()
            let grounded = commands.allSatisfy { command in
                guard let product = command["product"] as? [String: Any], let name = product["name"] as? String, product["quantity"] is NSNull,
                      let quote = command["evidenceText"] as? String, text.localizedCaseInsensitiveContains(name), quote.localizedCaseInsensitiveContains(name) else { return false }
                for key in ["brand", "size", "unit", "location"] { if let value = product[key] as? String, !quote.localizedCaseInsensitiveContains(value) { return false } }
                if let metadata = command["purchaseData"] as? [String: Any] { return metadata["unitPriceMinor"] is NSNull && metadata["totalMinor"] is NSNull && metadata["purchasedAt"] is NSNull }
                return true
            }
            if autoSaveClearAI && grounded { save() }
        } catch { self.error = error.localizedDescription + " Your source and draft remain available; retry explicitly." }
    }
    private func remove(_ id: UUID) { if let index = rows.firstIndex(where: { $0.id == id }) { previousRows = rows; previousEvidence = evidence; rows.remove(at: index); evidence.remove(at: index); Task { await persist() } } }
    private func save() {
        do {
            guard !rows.isEmpty, rows.count == evidence.count else { throw ItemOperations.Failure.invalidInput }
            let digest = SHA256.hash(data: Data((pages.isEmpty ? text : pages.compactMap(\.imageReference).joined(separator: "|")).utf8)).map { String(format: "%02x", $0) }.joined()
            let event = HouseholdVoiceRuntime.stableID("import:" + draftID.uuidString)
            let imageNames = pages.compactMap(\.imageReference)
            let commands = try rows.enumerated().map { index, row -> [String: Any] in
                let updated = row
                var command = try updated.command()
                command["sourceKind"] = receipt ? "receipt" : "text"; command["sourceID"] = digest
                if let amount = evidence[index].lineAmountMinor { command["lineAmountMinor"] = amount }
                command["sourceLineID"] = evidence[index].lineID
                command["sourceText"] = String(evidence[index].text.prefix(2000))
                command["sourceImages"] = imageNames
                return command
            }
            let message = try operations.executeHousehold(text: "", requestID: event, commands: commands)
            notice = message
            rows = []; evidence = []; previousRows = nil; previousEvidence = nil
            busy = true
            Task {
                defer { busy = false }
                do { try await store.remove(draftID); rows = []; evidence = []; pages = []; text = ""; draftID = UUID() }
                catch { self.error = "Saved successfully, but draft cleanup failed. Retry will not create duplicate purchases." }
            }
        } catch { self.error = error.localizedDescription }
    }
}

private struct ImportEvidence: Codable { var lineID: String; var text: String; var lineAmountMinor: Int64? = nil }
private struct ImportReview: Codable {
    var rows: [HouseholdEntryDraft]; var evidence: [ImportEvidence]
    var merchant: String; var currency: String; var dateKnown: Bool; var purchaseDate: Date; var csv: Bool; var finalAmounts: Bool? = nil
}

@MainActor
struct NativeCaptureSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var camera = CameraController()
    let receive: @MainActor @Sendable (Data) -> Void
    var body: some View {
        NavigationStack {
            VStack {
                CameraPreview(hardware: camera.hardware).ignoresSafeArea()
                if let message = camera.message { Text(message) }
                Button("Take photo", systemImage: "camera") { camera.capture { data in receive(data); dismiss() } }.disabled(!camera.ready)
            }
            .toolbar { Button("Cancel") { dismiss() } }
            .task { await camera.start() }.onDisappear { camera.stop() }
        }
    }
}
