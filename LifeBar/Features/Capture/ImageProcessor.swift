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
              ] as CFDictionary) else { throw CaptureFailure.invalidImage }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw CaptureFailure.invalidImage
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.7] as CFDictionary)
        guard CGImageDestinationFinalize(destination), output.length <= 2_000_000 else { throw CaptureFailure.tooLarge }
        let request = VNRecognizeTextRequest(); request.recognitionLevel = .accurate; request.usesLanguageCorrection = true
        do {
            try VNImageRequestHandler(cgImage: image).perform([request])
            let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
            return ProcessedCapture(jpeg: output as Data, text: String(text.prefix(16000)), ocrWarning: text.count > 16000 ? "OCR text was shortened. Original image evidence is retained; split a very long image into pages." : nil)
        } catch {
            return ProcessedCapture(jpeg: output as Data, text: "", ocrWarning: "Local OCR could not read this image. Cloud parsing or manual review is still available.")
        }
    }
}

enum CaptureFailure: LocalizedError {
    case invalidImage, tooLarge
    var errorDescription: String? {
        switch self { case .invalidImage: return "This image could not be read. Try another photo or edit the text."; case .tooLarge: return "Choose an image under 25 MB or a smaller file." }
    }
}
