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
    @State private var automaticFields: [String: String] = [:]
    @State private var paidTotal = ""
    @State private var printedSubtotal = ""
    @State private var printedDiscount = ""
    @State private var printedTax = ""
    @State private var totalCheck: String?
    @State private var replacingPage: UUID?
    @State private var replacementPhoto: PhotosPickerItem?
    @State private var replacementPicker = false
    @State private var sourceUndo: CaptureSourceSnapshot?
    @State private var matches: [[String: Any]] = []
    @State private var matchRevision: Int?
    @State private var reconcile = false
    @AppStorage("capture.autoSaveClearAI") private var autoSaveClearAI = true
    @State private var merchant = ""
    @State private var currency = ""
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
                        Button("Camera", systemImage: "camera") { replacingPage = nil; camera = true }
                        PhotosPicker(selection: $photos, maxSelectionCount: 20, matching: .images) { Label("Photos", systemImage: "photo") }
                        Button("Files", systemImage: "doc") { files = true }
                    }.disabled(busy)
                    PasteButton(payloadType: String.self) { values in text += (text.isEmpty ? "" : "\n") + values.joined(separator: "\n") }
                    DisclosureGroup("Text or original OCR") { TextEditor(text: $text).frame(minHeight: 120).accessibilityLabel("Editable source text") }
                    Text("Paste text here, choose Files / Open In, or select screenshots from Photos. Other apps decide which files they can send.").font(.caption).foregroundStyle(.secondary)
                    if !pages.isEmpty { Text("\(pages.count) pages/images retained locally. Original OCR text stays available.").font(.caption) }
                    if !pages.isEmpty {
                        DisclosureGroup("Pages in order (\(pages.count))") {
                            ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                                DisclosureGroup("Page \(index + 1)") {
                                    TextEditor(text: Binding(get: { pages.first(where: { $0.id == page.id })?.text ?? "" }, set: { updatePage(page.id, text: $0) }))
                                        .frame(minHeight: 90).accessibilityLabel("Text from page \(index + 1)")
                                    if let original = page.originalText { DisclosureGroup("Original OCR text") { Text(original).font(.caption) } }
                                    Button("Replace photo") { replacingPage = page.id; replacementPicker = true }
                                    Button("Retake page") { replacingPage = page.id; camera = true }
                                    Button("Move earlier") { movePage(page.id, by: -1) }.disabled(index == 0)
                                    Button("Move later") { movePage(page.id, by: 1) }.disabled(index == pages.count - 1)
                                    Button("Remove page", role: .destructive) { removePage(page.id) }
                                }
                            }
                        }
                    }
                    if sourceUndo != nil { Button("Undo page change") { restoreSource() } }
                    if pages.count > 1 { Toggle("Remove identical overlapping page boundaries", isOn: $overlap) }
                    Button("Read editable rows") { parse() }.disabled(busy || text.isEmpty && pages.isEmpty)
                    if Config.householdVoiceEnabled && !pages.isEmpty { Toggle("Save clear, grounded AI results automatically", isOn: $autoSaveClearAI); Button("Recognize with configured AI") { Task { await recognizeOnline() } }.disabled(busy) }
                    Text("Photos and handwriting use on-device Apple Vision. Local receipt parsing is a basic draft; unreadable or ambiguous fields stay editable, not verified AI facts.").font(.footnote).foregroundStyle(.secondary)
                }
                if receipt {
                    Section("Receipt details — optional") {
                        Toggle("Use printed item amounts as final item prices", isOn: $finalLineAmounts).disabled(currency.isEmpty)
                    Text("Leave this off if discounts, tax, deposits or other adjustments make the item amounts uncertain. Unknown paid totals stay excluded from spending reports.").font(.footnote)
                    TextField("Store", text: $merchant)
                        TextField("Total actually paid (optional)", text: $paidTotal).keyboardType(.decimalPad)
                        DisclosureGroup("Printed receipt figures") {
                            TextField("Subtotal", text: $printedSubtotal).keyboardType(.decimalPad)
                            TextField("Discount", text: $printedDiscount).keyboardType(.decimalPad)
                            TextField("Tax", text: $printedTax).keyboardType(.decimalPad)
                        }
                        Button("Check totals") { checkTotals() }
                        if let totalCheck { Text(totalCheck).font(.footnote).foregroundStyle(.secondary) }
                        Text("The paid total is counted once. Item amounts stay separate and can remain unknown.").font(.footnote).foregroundStyle(.secondary)
                        Picker("Currency for visible amounts", selection: $currency) { Text("Choose currency").tag(""); ForEach(RecordedMoney.currencies, id: \.self) { Text($0).tag($0) } }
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
                    } footer: { Text("One save and one Undo for the whole import. Purchases do not create stock or LifeBars.") }
                }
                if !rows.isEmpty || receipt && !paidTotal.isEmpty {
                    Button(receipt ? "Save purchase" : "Add to shopping list") { prepareSave() }.disabled(busy || parsedText != text)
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
                            automaticFields = review.automaticFields ?? [:]; paidTotal = review.paidTotal ?? ""; printedSubtotal = review.subtotal ?? ""; printedDiscount = review.discount ?? ""; printedTax = review.tax ?? ""
                        }
                        parsedText = text
                        notice = "Recovered your unfinished local import. Review before saving."
                    }
                } catch { self.error = error.localizedDescription }
            }
            .task(id: text) { do { try await Task.sleep(for: .milliseconds(350)); await persist() } catch { /* Newer typing cancels an obsolete draft save. */ } }
            .task(id: merchant + currency + paidTotal + printedSubtotal + printedDiscount + printedTax + String(dateKnown) + purchaseDate.description) { do { try await Task.sleep(for: .milliseconds(350)); await persist() } catch { } }
            .onChange(of: text) { _, value in if !rows.isEmpty && value != parsedText { rows = []; evidence = []; previousRows = nil; previousEvidence = nil; notice = "Source text changed. Read editable rows again before saving." } }
            .onChange(of: receipt) { _, new in if rows.contains(where: { $0.isPurchase != new }) { rows = []; evidence = [] } }
            .onChange(of: overlap) { _, _ in invalidateRows(); notice = "Page overlap option changed. Read editable rows again." }
            .onChange(of: finalLineAmounts) { _, value in
                for index in rows.indices where index < evidence.count {
                    if let amount = evidence[index].lineAmountMinor {
                        let prior = RecordedMoney.editable(amount, currency: "USD")
                        if rows[index].total.isEmpty || rows[index].total == prior { rows[index].total = value ? prior : "" }
                    }
                }
            }
            .onChange(of: merchant) { old, new in for i in rows.indices where rows[i].merchant == old { rows[i].merchant = new } }
            .onChange(of: currency) { old, new in for i in rows.indices where rows[i].currency == old || old.isEmpty && rows[i].currency == "USD" { rows[i].currency = new.isEmpty ? "USD" : new } }
            .onChange(of: dateKnown) { old, new in for i in rows.indices where rows[i].hasPurchaseDate == old { rows[i].hasPurchaseDate = new } }
            .onChange(of: purchaseDate) { old, new in for i in rows.indices where rows[i].purchaseDate == old { rows[i].purchaseDate = new } }
            .onChange(of: photos) { _, value in Task { for photo in value { do { if let data = try await photo.loadTransferable(type: Data.self) { await addImage(data) } } catch { self.error = error.localizedDescription } }; photos = [] } }
            .photosPicker(isPresented: $replacementPicker, selection: $replacementPhoto, matching: .images)
            .onChange(of: replacementPhoto) { _, value in
                Task { do { if let data = try await value?.loadTransferable(type: Data.self) { await addImage(data, replacing: replacingPage) } } catch { self.error = error.localizedDescription }; replacementPhoto = nil; replacingPage = nil }
            }
            .sheet(isPresented: $camera) { NativeCaptureSheet { data in let id = replacingPage; Task { await addImage(data, replacing: id); replacingPage = nil } } }
            .confirmationDialog("Could this be the same purchase you recorded earlier?", isPresented: $reconcile, titleVisibility: .visible) {
                ForEach(matches.indices, id: \.self) { index in
                    Button("Same purchase: " + matchTitle(matches[index])) { save(linkedTo: matches[index]["id"] as? String) }
                }
                Button("This is a separate purchase") { save() }
                Button("Decide later", role: .cancel) { Task { await persist() } }
            }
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
            imageReferences: pages.compactMap(\.imageReference), pages: pages, reviewData: try JSONEncoder().encode(ImportReview(rows: rows, evidence: evidence, merchant: merchant, currency: currency, dateKnown: dateKnown, purchaseDate: purchaseDate, csv: csv, finalAmounts: finalLineAmounts, paidTotal: paidTotal, subtotal: printedSubtotal, discount: printedDiscount, tax: printedTax, automaticFields: automaticFields)), updatedAt: .now)); return true }
        catch { self.error = "Draft could not be saved: " + error.localizedDescription; return false }
    }
    private func addImage(_ data: Data, replacing pageID: UUID? = nil) async {
        guard pageID != nil || pages.count < 30 else { error = "Use at most 30 pages per document."; return }
        busy = true; defer { busy = false }
        do {
            let processed = try await ImageProcessor().process(data)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let filename = SHA256.hash(data: processed.jpeg).map { String(format: "%02x", $0) }.joined() + ".jpg"
            try processed.jpeg.write(to: directory.appendingPathComponent(filename), options: [.atomic, .completeFileProtection])
            rememberSource()
            if let pageID {
                guard let index = pages.firstIndex(where: { $0.id == pageID }) else { throw ItemOperations.Failure.invalidInput }
                pages[index] = InputDraftPage(id: pageID, text: processed.text, imageReference: filename)
            } else { pages.append(InputDraftPage(id: UUID(), text: processed.text, imageReference: filename)) }
            text = pages.map(\.text).joined(separator: "\n")
            invalidateRows(); notice = processed.ocrWarning; await persist()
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
            if receipt {
                let facts = try HouseholdVoiceRuntime().call("receiptDetails", arguments: [inputPages])
                applyReceiptFacts(facts)
            }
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
                row.currency = value["currency"] as? String ?? (currency.isEmpty ? "USD" : currency)
                if let raw = value["purchasedAt"] as? String {
                    if let date = RecordedPurchaseDate.parse(raw) { row.hasPurchaseDate = true; row.purchaseDate = date; row.originalPurchaseDate = raw }
                }
                if let price = value["unitPriceMinor"] as? NSNumber { row.unitPrice = RecordedMoney.editable(price.int64Value, currency: row.currency) }
                return row
            }
            parsedText = text
            if receipt { checkTotals() }
            Task { await persist() }
            notice = "\(rows.count) editable rows. \(output["overlapRemoved"] as? Int ?? 0) overlapping lines removed by your selected option."
            if receipt && rows.isEmpty { notice = "No reliable item lines found. A known receipt total can still be saved without inventing item prices." }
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
                  commands.allSatisfy({ (receipt ? ["PURCHASE", "RECORD_TRANSACTION"] : ["ADD"]).contains($0["kind"] as? String ?? "") }),
                  let list = ShoppingListProjection.read(try HouseholdVoiceRuntime.data(state)) else { throw AIClientError.invalidResponse }
            parsedText = text
            if let header = commands.first(where: { $0["kind"] as? String == "RECORD_TRANSACTION" }), let data = header["purchaseData"] as? [String: Any] {
                merchant = data["merchant"] as? String ?? merchant; currency = data["currency"] as? String ?? currency
                if let amount = data["totalMinor"] as? NSNumber { paidTotal = RecordedMoney.editable(amount.int64Value, currency: currency) }
                if let raw = data["purchasedAt"] as? String, let date = RecordedPurchaseDate.parse(raw) { dateKnown = true; purchaseDate = date }
            }
            let itemCommands = commands.filter { $0["kind"] as? String != "RECORD_TRANSACTION" }
            rows = try itemCommands.map { command in
                guard let product = command["product"] as? [String: Any] else { throw AIClientError.invalidResponse }
                let metadata = command["purchaseData"] as? [String: Any] ?? [:]
                let projected = ShoppingListProjection.Row(id: "", product: product, purchasedAt: metadata["purchasedAt"] as? String, metadata: metadata)
                return HouseholdEntryDraft(list: list, row: projected, isPurchase: receipt, newRecord: true)
            }
            evidence = itemCommands.enumerated().map { ImportEvidence(lineID: String($0.offset), text: $0.element["evidenceText"] as? String ?? "") }
            notice = "AI results are editable drafts. No household operation has run yet."; await persist()
            let grounded = commands.allSatisfy { command in
                guard let product = command["product"] as? [String: Any], let name = product["name"] as? String, product["quantity"] is NSNull,
                      let quote = command["evidenceText"] as? String, text.localizedCaseInsensitiveContains(name), quote.localizedCaseInsensitiveContains(name) else { return false }
                for key in ["brand", "size", "unit", "location"] { if let value = product[key] as? String, !quote.localizedCaseInsensitiveContains(value) { return false } }
                if let metadata = command["purchaseData"] as? [String: Any] { return metadata["unitPriceMinor"] is NSNull && metadata["totalMinor"] is NSNull && metadata["purchasedAt"] is NSNull }
                return true
            }
            if autoSaveClearAI && grounded && paidTotal.isEmpty { prepareSave() }
        } catch { self.error = error.localizedDescription + " Your source and draft remain available; retry explicitly." }
    }
    private func applyReceiptFacts(_ facts: [String: Any]) {
        func value(_ key: String, current: String, proposed: String) -> String {
            let result = current.isEmpty || current == automaticFields[key] ? proposed : current
            automaticFields[key] = proposed; return result
        }
        merchant = value("merchant", current: merchant, proposed: facts["merchant"] as? String ?? "")
        currency = value("currency", current: currency, proposed: facts["currency"] as? String ?? "")
        let code = currency.isEmpty ? "USD" : currency
        paidTotal = value("total", current: paidTotal, proposed: RecordedMoney.editable((facts["totalMinor"] as? NSNumber)?.int64Value, currency: code))
        printedSubtotal = value("subtotal", current: printedSubtotal, proposed: RecordedMoney.editable((facts["subtotalMinor"] as? NSNumber)?.int64Value, currency: code))
        printedDiscount = value("discount", current: printedDiscount, proposed: RecordedMoney.editable((facts["discountMinor"] as? NSNumber)?.int64Value, currency: code))
        printedTax = value("tax", current: printedTax, proposed: RecordedMoney.editable((facts["taxMinor"] as? NSNumber)?.int64Value, currency: code))
        let wasAutomaticDate = automaticFields["date"].flatMap(RecordedPurchaseDate.parse) == purchaseDate
        if !dateKnown || wasAutomaticDate {
            if let raw = facts["purchasedAt"] as? String, let date = RecordedPurchaseDate.parse(raw), date <= .now { dateKnown = true; purchaseDate = date; automaticFields["date"] = raw }
            else if wasAutomaticDate { dateKnown = false; automaticFields["date"] = nil }
        }
    }
    private func invalidateRows() { parsedText = ""; rows = []; evidence = []; previousRows = nil; previousEvidence = nil; matchRevision = nil }
    private func rememberSource() { sourceUndo = CaptureSourceSnapshot(pages: pages, text: text, parsedText: parsedText, rows: rows, evidence: evidence, values: [merchant, currency, paidTotal, printedSubtotal, printedDiscount, printedTax], dateKnown: dateKnown, purchaseDate: purchaseDate, automaticFields: automaticFields) }
    private func restoreSource() {
        guard let saved = sourceUndo else { return }; pages = saved.pages; text = saved.text; parsedText = saved.parsedText; rows = saved.rows; evidence = saved.evidence; merchant = saved.values[0]; currency = saved.values[1]; paidTotal = saved.values[2]; printedSubtotal = saved.values[3]; printedDiscount = saved.values[4]; printedTax = saved.values[5]; dateKnown = saved.dateKnown; purchaseDate = saved.purchaseDate; automaticFields = saved.automaticFields; sourceUndo = nil; Task { await persist() }
    }
    private func updatePage(_ id: UUID, text value: String) {
        guard let index = pages.firstIndex(where: { $0.id == id }) else { return }; rememberSource(); if pages[index].originalText == nil { pages[index].originalText = pages[index].text }; pages[index].text = value; text = pages.map(\.text).joined(separator: "\n"); invalidateRows(); Task { await persist() }
    }
    private func movePage(_ id: UUID, by offset: Int) {
        guard let index = pages.firstIndex(where: { $0.id == id }), pages.indices.contains(index + offset) else { return }; rememberSource(); pages.swapAt(index, index + offset); text = pages.map(\.text).joined(separator: "\n"); invalidateRows(); Task { await persist() }
    }
    private func removePage(_ id: UUID) { rememberSource(); pages.removeAll { $0.id == id }; text = pages.map(\.text).joined(separator: "\n"); invalidateRows(); Task { await persist() } }
    private func receiptHeader(listID: String) throws -> [String: Any] {
        let state = try operations.householdState()
        var draft = RecordedTransactionDraft(listID: listID, revision: state["revision"] as? Int ?? 0)
        draft.merchant = merchant; draft.currency = currency; draft.total = paidTotal; draft.subtotal = printedSubtotal; draft.discount = printedDiscount; draft.tax = printedTax; draft.hasDate = dateKnown; draft.date = purchaseDate
        return try draft.command()
    }
    private func checkTotals() {
        do {
            let facts = try receiptHeader(listID: rows.first?.listID ?? "groceries")
            let lines = evidence.map { ["lineAmountMinor": $0.lineAmountMinor.map { $0 as Any } ?? NSNull()] }
            let check = try HouseholdVoiceRuntime().call("receiptCheck", arguments: [facts, lines])
            totalCheck = check["warning"] as? String ?? "Printed figures are consistent. Missing amounts remain unknown."
        } catch { totalCheck = "Choose a currency and check the printed amounts; unknown fields can stay blank." }
    }
    private func prepareSave() {
        do {
            matchRevision = nil
            if receipt {
                let state = try operations.householdState(), header = try receiptHeader(listID: rows.first?.listID ?? state["selectedListID"] as? String ?? "groceries")
                matches = try operations.householdReport("transactionCandidates", arguments: [header])["rows"] as? [[String: Any]] ?? []
                matchRevision = state["revision"] as? Int
                if !matches.isEmpty { reconcile = true; return }
            }
            save()
        } catch { self.error = error.localizedDescription }
    }
    private func matchTitle(_ record: [String: Any]) -> String {
        var title = record["merchant"] as? String ?? "Purchase"
        if let date = record["purchasedAt"] as? String { title += " · " + date }
        if let amount = record["totalMinor"] as? NSNumber, let currency = record["currency"] as? String { title += " · " + RecordedMoney.display(amount.int64Value, currency: currency) }
        return title
    }
    private func remove(_ id: UUID) { if let index = rows.firstIndex(where: { $0.id == id }) { previousRows = rows; previousEvidence = evidence; rows.remove(at: index); evidence.remove(at: index); Task { await persist() } } }
    private func save(linkedTo transactionID: String? = nil) {
        do {
            guard (!rows.isEmpty || receipt && !paidTotal.isEmpty), rows.count == evidence.count else { throw ItemOperations.Failure.invalidInput }
            let digest = SHA256.hash(data: Data((pages.isEmpty ? text : pages.compactMap(\.imageReference).joined(separator: "|")).utf8)).map { String(format: "%02x", $0) }.joined()
            let event = HouseholdVoiceRuntime.stableID("import:" + draftID.uuidString)
            let imageNames = pages.compactMap(\.imageReference)
            let current = try operations.householdState()
            guard let list = ShoppingListProjection.read(try HouseholdVoiceRuntime.data(current)) else { throw ItemOperations.Failure.invalidInput }
            let linked = (current["transactions"] as? [[String: Any]])?.first(where: { $0["id"] as? String == transactionID })
            var header = try receiptHeader(listID: linked?["listID"] as? String ?? rows.first?.listID ?? list.id)
            if let transactionID { header["targetID"] = transactionID; header["confirmed"] = true }
            header["sourceKind"] = "receipt"; header["sourceID"] = digest; header["sourceImages"] = imageNames; header["sourceText"] = String(text.prefix(2000))
            var commands = try rows.enumerated().map { index, row -> [String: Any] in
                let updated = row
                var command = try updated.command()
                if receipt { command["listID"] = header["listID"] }
                command["sourceKind"] = receipt ? "receipt" : "text"; command["sourceID"] = digest
                if let amount = evidence[index].lineAmountMinor { command["lineAmountMinor"] = amount }
                command["sourceLineID"] = evidence[index].lineID
                command["sourceText"] = String(evidence[index].text.prefix(2000))
                command["sourceImages"] = imageNames
                return command
            }
            if receipt { commands.insert(header, at: 0) }
            let message = try operations.executeHousehold(text: "", requestID: event, commands: commands, expectedRevision: matchRevision)
            notice = message
            rows = []; evidence = []; previousRows = nil; previousEvidence = nil; sourceUndo = nil; matchRevision = nil
            busy = true
            Task {
                defer { busy = false }
                do { try await store.remove(draftID); rows = []; evidence = []; pages = []; text = ""; draftID = UUID(); paidTotal = ""; printedSubtotal = ""; printedDiscount = ""; printedTax = ""; merchant = ""; dateKnown = false; totalCheck = nil; automaticFields = [:] }
                catch { self.error = "Saved successfully, but draft cleanup failed. Retry will not create duplicate purchases." }
            }
        } catch { self.error = error.localizedDescription }
    }
}

private struct CaptureSourceSnapshot { var pages: [InputDraftPage]; var text: String; var parsedText: String; var rows: [HouseholdEntryDraft]; var evidence: [ImportEvidence]; var values: [String]; var dateKnown: Bool; var purchaseDate: Date; var automaticFields: [String: String] }
private struct ImportEvidence: Codable { var lineID: String; var text: String; var lineAmountMinor: Int64? = nil }
private struct ImportReview: Codable {
    var rows: [HouseholdEntryDraft]; var evidence: [ImportEvidence]
    var merchant: String; var currency: String; var dateKnown: Bool; var purchaseDate: Date; var csv: Bool; var finalAmounts: Bool? = nil
    var paidTotal: String? = nil; var subtotal: String? = nil; var discount: String? = nil; var tax: String? = nil
    var automaticFields: [String: String]? = nil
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
