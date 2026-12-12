import SwiftUI
import SwiftData
import PDFKit
import CoreText
import UIKit
import UniformTypeIdentifiers

@MainActor
struct ListSharingView: View {
    @Environment(\.modelContext) private var context
    let listID: String
    @State private var export: [String: Any] = [:]
    @State private var activity: ExportActivity?
    @State private var error: String?
    var body: some View {
        List {
            NavigationLink("Editable web link (Free)") { WebListSharingView(listID: listID) }
            Section("Share this shopping list") {
                Text(export["text"] as? String ?? "Loading list…")
                Button("Share plain text") { share { [export["text"] as? String ?? ""] } }
                Button("Share / save CSV") { share { [try file(Data((export["csv"] as? String ?? "").utf8), extension: "csv")] } }
                Button("Share / save PDF") { share { [try file(pdf(), extension: "pdf")] } }
                Button("Share list images") { share {
                    guard let document = PDFDocument(data: try pdf()), document.pageCount <= 30 else { throw ItemOperations.Failure.invalidInput }
                    return (0..<document.pageCount).compactMap { document.page(at: $0)?.thumbnail(of: CGSize(width: 1190, height: 1684), for: .mediaBox) }
                } }
                Button("Print") {
                    do {
                        let controller = UIPrintInteractionController.shared
                        controller.printingItem = try pdf()
                        controller.present(animated: true) { _, _, failure in if let failure { error = failure.localizedDescription } }
                    } catch { self.error = error.localizedDescription }
                }
                Text("Only this selected pending list is exported. Downloaded copies cannot be revoked.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Share list")
        .task {
            do { export = try ItemOperations(container: context.container).householdReport("exportList", arguments: [listID]) }
            catch { self.error = error.localizedDescription }
        }
        .sheet(item: $activity) { ExportActivitySheet(items: $0.items) }
        .alert("Could not export", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "Your list is unchanged.") }
    }
    private func pdf() throws -> Data {
        guard let text = export["text"] as? String else { throw ItemOperations.Failure.invalidInput }
        let page = CGRect(x: 0, y: 0, width: 595, height: 842), padding: CGFloat = 36
        let font = UIFont.preferredFont(forTextStyle: .body)
        let style: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black]
        let content = NSAttributedString(string: text, attributes: style)
        let framesetter = CTFramesetterCreateWithAttributedString(content as CFAttributedString)
        return UIGraphicsPDFRenderer(bounds: page).pdfData { renderer in
            var offset = 0
            repeat {
                renderer.beginPage()
                let drawing = renderer.cgContext
                drawing.saveGState(); drawing.translateBy(x: 0, y: page.height); drawing.scaleBy(x: 1, y: -1)
                let path = CGPath(rect: page.insetBy(dx: padding, dy: padding), transform: nil)
                let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: offset, length: 0), path, nil)
                CTFrameDraw(frame, drawing); drawing.restoreGState()
                let visible = CTFrameGetVisibleStringRange(frame)
                guard visible.length > 0 else { break }
                offset += visible.length
            } while offset < content.length
        }
    }

    private func file(_ data: Data, extension suffix: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("LifeBarExports", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension(suffix)
        try data.write(to: url, options: [.atomic, .completeFileProtection]); return url
    }
    private func share(_ make: () throws -> [Any]) { do { activity = ExportActivity(items: try make()) } catch { self.error = error.localizedDescription } }
}
struct ExportActivity: Identifiable { let id = UUID(); let items: [Any] }
struct ExportActivitySheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) { }
}
