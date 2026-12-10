import Foundation
@preconcurrency import Speech
@preconcurrency import AVFoundation
import Observation

/// The audio callback only appends buffers to Apple's recognition request.
private final class SpeechBuffer: @unchecked Sendable {
    let request = SFSpeechAudioBufferRecognitionRequest()
}
@MainActor
@Observable
final class SpeechController {
    var isRecording = false
    var finalTranscript: String?
    var message: String?
    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var recognition: SFSpeechRecognitionTask?
    @ObservationIgnored private var buffer: SpeechBuffer?
    @ObservationIgnored private var tapInstalled = false
    @ObservationIgnored private var starting = false
    @ObservationIgnored private var sessionID: UUID?
    func start(update: @escaping @MainActor @Sendable (String) -> Void) async {
        guard !isRecording, !starting else { return }
        finalTranscript = nil
        starting = true; let token = UUID(); sessionID = token
        defer { starting = false }
        let authorization = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard authorization == .authorized else { message = "Speech access is off. Type or paste your command instead."; return }
        guard sessionID == token else { return }
        guard await AVAudioApplication.requestRecordPermission() else { message = "Microphone access is off. Text entry is still available."; return }
        guard sessionID == token else { return }
        guard let recognizer = SFSpeechRecognizer(locale: Locale.current), recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            message = "On-device speech is unavailable for this language. Type or paste instead."; return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement)
            try session.setActive(true)
            let buffer = SpeechBuffer(); self.buffer = buffer
            buffer.request.requiresOnDeviceRecognition = true
            buffer.request.shouldReportPartialResults = true
            let node = engine.inputNode
            let format = node.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { throw LocalCommandParser.Failure.unsupported }
            node.installTap(onBus: 0, bufferSize: 1024, format: format) { audio, _ in buffer.request.append(audio) }
            tapInstalled = true
            recognition = recognizer.recognitionTask(with: buffer.request) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let finished = result?.isFinal == true || error != nil
                let errorMessage = error?.localizedDescription
                let isFinal = result?.isFinal == true && error == nil
                Task { @MainActor in
                    guard self?.sessionID == token else { return }
                    if let text { update(text); if isFinal { self?.finalTranscript = text } }
                    if finished { self?.stop(); self?.message = errorMessage }
                }
            }
            engine.prepare(); try engine.start(); isRecording = true; message = nil
        } catch { stop(); message = error.localizedDescription }
    }
    func stop() {
        sessionID = nil
        if engine.isRunning { engine.stop() }
        if tapInstalled { engine.inputNode.removeTap(onBus: 0); tapInstalled = false }
        buffer?.request.endAudio(); recognition?.cancel(); recognition = nil; buffer = nil; isRecording = false
        do { try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        catch { message = error.localizedDescription }
    }
}
