import Foundation
import Vision
import ImageIO
import UniformTypeIdentifiers

struct ProcessedCapture: Sendable { let jpeg: Data; let text: String; let ocrWarning: String? }
actor ImageProcessor {
    func process(_ data: Data) throws -> ProcessedCapture {
        guard data.count <= 25_000_000, let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 1600,
                kCGImageSourceCreateThumbnailWithTransform: true,
              ] as CFDictionary) else { throw AIClientError.invalidResponse }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw AIClientError.invalidResponse
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.7] as CFDictionary)
        guard CGImageDestinationFinalize(destination), output.length <= 2_000_000 else { throw AIClientError.payloadTooLarge }
        let request = VNRecognizeTextRequest(); request.recognitionLevel = .accurate; request.usesLanguageCorrection = true
        do {
            try VNImageRequestHandler(cgImage: image).perform([request])
            let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
            return ProcessedCapture(jpeg: output as Data, text: String(text.prefix(16000)), ocrWarning: nil)
        } catch {
            return ProcessedCapture(jpeg: output as Data, text: "", ocrWarning: "Local OCR could not read this image. Cloud parsing or manual review is still available.")
        }
    }
}
enum LocalOCRFallback {
    static func items(from text: String) -> [WorkerItemDTO] {
        text.split(whereSeparator: \.isNewline).map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { line in
                !line.isEmpty && line.rangeOfCharacter(from: .letters) != nil &&
                line.range(of: "^(tax|vat|subtotal|total|discount|payment|change|cash|visa|mastercard)\\b", options: [.regularExpression, .caseInsensitive]) == nil &&
                line.range(of: "\\b(exp|expiry|expires|best before|use by)\\b", options: [.regularExpression, .caseInsensitive]) == nil
            }.prefix(50).map { line in
                WorkerItemDTO(name: String(line.prefix(200)), quantity: 1, category: .food, storageLocation: .fridge,
                    priceUSD: nil, cycleDays: nil, dateSource: .none, expiryDate: nil, purchaseDate: nil,
                    dateEvidence: nil, uncertainFields: ["name", "quantity", "storageLocation"], needsReview: true)
            }
    }
}
