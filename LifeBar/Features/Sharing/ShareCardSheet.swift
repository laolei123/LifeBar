import SwiftUI
import UniformTypeIdentifiers

struct SharePNGDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.png]
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
@MainActor
struct ShareCardSheet: View {
    @Environment(\.dismiss) private var dismiss
    let payload: ShareCardPayload
    @State private var theme: AppTheme
    @State private var rendered: Image?
    @State private var png: Data?
    @State private var exporting = false
    @State private var message: String?
    init(payload: ShareCardPayload, initialTheme: AppTheme) {
        self.payload = payload; _theme = State(initialValue: initialTheme)
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Picker("Card theme", selection: $theme) {
                        ForEach(AppTheme.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    GeometryReader { geometry in
                        let scale = min(1, geometry.size.width / ShareCardView.exportWidth)
                        ShareCardView(payload: payload, theme: theme)
                            .scaleEffect(scale, anchor: .topLeading)
                    }.aspectRatio(4.0 / 5.0, contentMode: .fit)
                    if let rendered, let png {
                        HStack {
                            ShareLink(item: rendered, preview: SharePreview(payload.subject, image: rendered)) {
                                Label("Share card", systemImage: "square.and.arrow.up")
                            }.buttonStyle(.borderedProminent)
                            Button("Save PNG", systemImage: "arrow.down.document") { exporting = true }.buttonStyle(.bordered)
                        }
                        .fileExporter(isPresented: $exporting, document: SharePNGDocument(data: png), contentType: .png,
                                      defaultFilename: "LifeBar-\(payload.template.rawValue)") { result in
                            if case .failure(let error) = result { message = error.localizedDescription }
                        }
                    } else {
                        Button("Prepare share preview", systemImage: "arrow.clockwise") { render() }
                    }
                    if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
                    Text("Preview before sharing. Save PNG uses Files; sharing destinations are provided by iOS.")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding()
            }
            .navigationTitle("Fun Share Card")
            .toolbar { Button("Done") { dismiss() } }
            .task(id: payload) { render() }
            .onChange(of: theme) { _, _ in render() }
        }
    }
    private func render() {
        rendered = nil; png = nil; message = nil
        let renderer = ImageRenderer(content: ShareCardView(payload: payload, theme: theme)
            .environment(\.dynamicTypeSize, .large).environment(\.displayScale, 2))
        renderer.scale = 2
        guard let image = renderer.uiImage, let data = image.pngData() else {
            message = "The card preview could not be rendered. Try again."; return
        }
        rendered = Image(uiImage: image); png = data
    }
}
