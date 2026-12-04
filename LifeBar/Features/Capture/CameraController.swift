import Foundation
@preconcurrency import AVFoundation
import Observation
import SwiftUI
import UIKit

/// AVCaptureSession/output/handler mutations are confined to `queue`.
/// The preview layer may reference the session; it never configures or starts it.
final class CameraHardware: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.leisir.lifebar.camera")
    private let output = AVCapturePhotoOutput()
    private var configured = false
    private var handlers: [Int64: @Sendable (Data?, String?) -> Void] = [:]
    func start(completion: @escaping @Sendable (String?) -> Void) {
        queue.async { [self] in
            do {
                if !configured {
                    session.beginConfiguration()
                    defer { session.commitConfiguration() }
                    session.sessionPreset = .photo
                    guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
                        completion("No camera is available. Import from Photos instead."); return
                    }
                    let input = try AVCaptureDeviceInput(device: device)
                    guard session.canAddInput(input), session.canAddOutput(output) else {
                        completion("Camera setup failed. Import from Photos instead."); return
                    }
                    session.addInput(input); session.addOutput(output)
                    output.maxPhotoQualityPrioritization = .speed
                    configured = true
                }
                session.startRunning(); completion(nil)
            } catch { completion(error.localizedDescription) }
        }
    }
    func capture(completion: @escaping @Sendable (Data?, String?) -> Void) {
        queue.async { [self] in
            guard configured, session.isRunning else { completion(nil, "Camera is not ready."); return }
            let settings = output.availablePhotoCodecTypes.contains(.jpeg)
                ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg]) : AVCapturePhotoSettings()
            settings.photoQualityPrioritization = .speed
            handlers[settings.uniqueID] = completion
            output.capturePhoto(with: settings, delegate: self)
        }
    }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let id = photo.resolvedSettings.uniqueID
        let data = photo.fileDataRepresentation()
        let message = error?.localizedDescription
        queue.async { [self] in handlers.removeValue(forKey: id)?(data, message) }
    }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        guard let error else { return }
        let message = error.localizedDescription
        let id = resolvedSettings.uniqueID
        queue.async { [self] in handlers.removeValue(forKey: id)?(nil, message) }
    }
    func stop() { queue.async { [self] in if session.isRunning { session.stopRunning() } } }
}
@MainActor
@Observable
final class CameraController {
    @ObservationIgnored let hardware = CameraHardware()
    var message: String?
    var ready = false
    @ObservationIgnored private var activationID: UUID?
    func start() async {
        let token = UUID(); activationID = token
        let allowed = await AVCaptureDevice.requestAccess(for: .video)
        guard activationID == token else { return }
        guard allowed else { message = "Camera access is off. Enable it in iOS Settings or use Photos."; return }
        hardware.start { [weak self] message in
            Task { @MainActor in
                guard self?.activationID == token else { return }
                self?.message = message; self?.ready = message == nil
            }
        }
    }
    func capture(receive: @escaping @MainActor @Sendable (Data) -> Void) {
        hardware.capture { [weak self] data, message in
            Task { @MainActor in
                if let data { receive(data) }
                else { self?.message = message ?? "The photo could not be captured." }
            }
        }
    }
    func stop() { activationID = nil; ready = false; hardware.stop() }
}
struct CameraPreview: UIViewRepresentable {
    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    }
    let hardware: CameraHardware
    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        if let layer = view.layer as? AVCaptureVideoPreviewLayer { layer.session = hardware.session; layer.videoGravity = .resizeAspectFill }
        return view
    }
    func updateUIView(_ uiView: PreviewView, context: Context) { }
}
