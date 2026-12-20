import AVFoundation
import UIKit

/// Walt, the radio man. Plays his recorded lines if there are any, otherwise the phone reads them in a low voice.
/// Short game messages ("Reloading", "Health 60") are read quickly in the same voice.
final class Narrator: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    private let synth = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    var rate: Float = 0.5
    var onFinished: (() -> Void)?
    var onSpeaking: ((Bool) -> Void)?
    private(set) var speaking = false

    override init() {
        super.init()
        synth.delegate = self
        synth.usesApplicationAudioSession = true
    }

    private lazy var voice: AVSpeechSynthesisVoice? = {
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") }
        // A deeper male voice if the phone has one.
        let preferred = ["com.apple.voice.premium.en-US.Evan", "com.apple.voice.enhanced.en-US.Evan",
                         "com.apple.voice.enhanced.en-GB.Daniel", "com.apple.voice.compact.en-GB.Daniel",
                         "com.apple.voice.compact.en-US.Fred"]
        for id in preferred { if let v = voices.first(where: { $0.identifier == id }) { return v } }
        return AVSpeechSynthesisVoice(language: "en-US")
    }()

    /// One of Walt's lines.
    func say(_ line: Line, interrupt: Bool = true) {
        if interrupt { stop() }
        if let url = Bundle.main.url(forResource: line.id, withExtension: "m4a", subdirectory: "Voice"),
           let p = try? AVAudioPlayer(contentsOf: url) {
            player = p
            p.delegate = self
            p.play()
            setSpeaking(true)
            return
        }
        speak(line.text, interrupt: false, slow: true)
    }

    /// Any text. `slow` is for story lines; game messages are quicker.
    func speak(_ text: String, interrupt: Bool = true, slow: Bool = false) {
        guard !text.isEmpty else { return }
        if interrupt { stop() }
        let u = AVSpeechUtterance(string: text)
        u.voice = voice
        u.rate = slow ? rate * 0.92 : min(0.62, rate + 0.06)
        u.pitchMultiplier = 0.78
        u.preUtteranceDelay = 0
        synth.speak(u)
        setSpeaking(true)
    }

    func stop() {
        player?.stop()
        player = nil
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        setSpeaking(false)
    }

    private func setSpeaking(_ on: Bool) {
        guard speaking != on else { return }
        speaking = on
        onSpeaking?(on)
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        if !s.isSpeaking { setSpeaking(false); onFinished?() }
    }

    func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully flag: Bool) {
        setSpeaking(false)
        onFinished?()
    }
}

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func shot() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func heavy() { UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }
    static func hurt() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
    static func good() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}
