import AVFoundation
import Foundation
import Speech

/// On-device speech-to-text for the practice screen.
///
/// Local-only by construction: `requiresOnDeviceRecognition = true` means
/// audio NEVER goes to Apple's servers — recognition fails rather than
/// falling back to the network.
@Observable @MainActor
final class SpeechService {
    enum State: Equatable {
        case idle
        case recording
        case denied  // mic or speech permission refused
        case unavailable(String)  // no on-device model, no recognizer, ...
    }

    private(set) var state: State = .idle
    /// Live transcript of the CURRENT recording session.
    private(set) var transcript = ""

    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?

    var isRecording: Bool { state == .recording }

    func toggle() async {
        if isRecording { stop() } else { await start() }
    }

    func start() async {
        guard !isRecording else { return }
        transcript = ""

        guard await requestPermissions() else {
            state = .denied
            return
        }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
            recognizer.isAvailable
        else {
            state = .unavailable("English speech recognition is not available on this device.")
            return
        }
        guard recognizer.supportsOnDeviceRecognition else {
            state = .unavailable(
                "On-device recognition isn't supported here, and Vistalk never sends audio to the cloud.")
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true  // never leaves the device
        request.shouldReportPartialResults = true
        recognitionRequest = request

        #if os(iOS)
            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.record, mode: .measurement, options: .duckOthers)
                try session.setActive(true, options: .notifyOthersOnDeactivation)
            } catch {
                state = .unavailable("Could not start the microphone: \(error.localizedDescription)")
                return
            }
        #endif

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else {
            state = .unavailable("No microphone input was found.")
            return
        }
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let result {
                    self.transcript = result.bestTranscription.formattedString
                }
                if error != nil || (result?.isFinal ?? false) {
                    self.finishAudio()
                }
            }
        }

        do {
            audioEngine.prepare()
            try audioEngine.start()
            state = .recording
        } catch {
            finishAudio()
            state = .unavailable("Could not start the microphone: \(error.localizedDescription)")
        }
    }

    func stop() {
        recognitionRequest?.endAudio()
        finishAudio()
        state = .idle
    }

    private func finishAudio() {
        if audioEngine.isRunning { audioEngine.stop() }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
        if state == .recording { state = .idle }
    }

    private func requestPermissions() async -> Bool {
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
        guard speech else { return false }
        return await AVCaptureDevice.requestAccess(for: .audio)
    }
}

/// Merges a live transcript into the text the learner already typed:
/// typed text stays, dictation appends with exactly one separating space.
/// (Pure function so it's unit-testable without a microphone.)
func mergeTranscript(typed: String, transcript: String) -> String {
    let base = typed.trimmingCharacters(in: .whitespacesAndNewlines)
    let spoken = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
    if base.isEmpty { return spoken }
    if spoken.isEmpty { return base }
    return base + " " + spoken
}
