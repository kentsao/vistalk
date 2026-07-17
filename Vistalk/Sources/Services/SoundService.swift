import AVFoundation
import Foundation

/// Light interface sounds, synthesized at runtime (no audio assets, nothing
/// to license). Off with one toggle in Settings. Short sine "pops" with an
/// exponential decay — closer to a soft marimba than a beep.
@MainActor
final class SoundService {
    static let shared = SoundService()
    static let enabledKey = "soundsEnabled"

    enum Effect: CaseIterable {
        case tap  // button presses
        case reveal  // hint revealed
        case success  // assessment arrived / topic generated
        case error  // something failed

        var notes: [(frequency: Double, duration: Double)] {
            switch self {
            case .tap: [(880, 0.06)]
            case .reveal: [(659.3, 0.09)]
            case .success: [(523.3, 0.09), (659.3, 0.09), (784.0, 0.14)]
            case .error: [(196.0, 0.18)]
            }
        }
    }

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var buffers: [Effect: AVAudioPCMBuffer] = [:]
    private var started = false

    func play(_ effect: Effect) {
        guard Self.isEnabled, startIfNeeded(), let buffer = buffers[effect] else { return }
        player.scheduleBuffer(buffer, at: nil)
        player.play()
    }

    private func startIfNeeded() -> Bool {
        if started { return true }
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.35
        for effect in Effect.allCases {
            buffers[effect] = Self.render(effect: effect, format: format)
        }
        do {
            try engine.start()
            started = true
            return true
        } catch {
            return false  // e.g. mic session active on iOS — just stay silent
        }
    }

    private static func render(effect: Effect, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate
        let totalSeconds = effect.notes.reduce(0) { $0 + $1.duration }
        let frames = AVAudioFrameCount(totalSeconds * rate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
            let samples = buffer.floatChannelData?[0]
        else { return nil }
        var frame = 0
        for note in effect.notes {
            let noteFrames = Int(note.duration * rate)
            for i in 0..<noteFrames {
                let t = Double(i) / rate
                let envelope = exp(-t * 22)  // fast decay = soft "pop"
                samples[frame] = Float(sin(2 * .pi * note.frequency * t) * envelope * 0.8)
                frame += 1
            }
        }
        buffer.frameLength = AVAudioFrameCount(frame)
        return buffer
    }
}
