import AVFoundation
import Foundation

@MainActor
final class VoiceEngineService: NSObject {

    /// The engineer's voice: a male Indian English voice, the best one installed, found once.
    static let voice: AVSpeechSynthesisVoice? = bestVoice()

    /// The voice, pitch and pacing every spoken line uses, so the engineer sounds the same everywhere in the app.
    static func configure(_ utterance: AVSpeechUtterance, rate: Float? = nil) {
        utterance.voice = voice ?? AVSpeechSynthesisVoice(language: "en-IN")
        utterance.rate = rate ?? defaultRate
        // A little lower than the voice's own pitch, and a breath before and after, so it sounds spoken rather than read
        utterance.pitchMultiplier = 0.94
        utterance.volume = 1
        utterance.preUtteranceDelay = 0.08
        utterance.postUtteranceDelay = 0.1
    }

    /// A touch slower than the system default: Indian English voices rush at the default rate
    static let defaultRate: Float = AVSpeechUtteranceDefaultSpeechRate * 0.96

    /// Called with the range of the word about to be spoken, in the text passed to `speak`.
    var onWord: ((NSRange) -> Void)?
    /// Called when the speech ends or is stopped.
    var onFinish: (() -> Void)?

    var rate: Float = VoiceEngineService.defaultRate

    /// The synthesizers last as long as the app. Making and releasing them as screens are rebuilt (the tour rebuilds
    /// Explain at each step) can deadlock iOS's text-to-speech and freeze the app.
    private static let lineSynthesizer = AVSpeechSynthesizer()
    /// Reads the learner's own words back, apart from the engineer's lines
    static let replaySynthesizer = AVSpeechSynthesizer()

    /// The one delegate the engineer's synthesizer ever has. It lasts as long as the app and passes events to whoever is
    /// speaking now, so the system is never left holding a delegate that belonged to a screen that has since been rebuilt.
    private static let relay = SpeechRelay()

    /// Utterances handed to a synthesizer are kept for a while after they are stopped or replaced: the system's speech code
    /// still works on them from the main queue, and releasing the last reference early crashed it (objc_retain in TextToSpeech).
    private static var recentUtterances: [AVSpeechUtterance] = []

    /// Synthesizers that have been given something to say and not been stopped since.
    private static var busy: Set<ObjectIdentifier> = []

    /// Speaks through `synthesizer`, keeping the utterance alive and ensuring `.playback` is active.
    static func speakWithSession(_ utterance: AVSpeechUtterance, on synthesizer: AVSpeechSynthesizer) {
        if AppAudioSession.currentMode() == .playback {
            say(utterance, on: synthesizer)
        } else {
            Task { @MainActor in
                await ensurePlaybackSession()
                say(utterance, on: synthesizer)
            }
        }
    }

    /// Speaks through `synthesizer`, keeping the utterance alive.
    static func say(_ utterance: AVSpeechUtterance, on synthesizer: AVSpeechSynthesizer) {
        recentUtterances.append(utterance)
        if recentUtterances.count > 24 { recentUtterances.removeFirst(recentUtterances.count - 24) }
        busy.insert(ObjectIdentifier(synthesizer))
        synthesizer.speak(utterance)
    }

    /// Stops `synthesizer` only if it has been given something since the last stop, including a line still waiting to start.
    /// A stop sent to an idle synthesizer does nothing useful, and screens send many of them as they change.
    static func silence(_ synthesizer: AVSpeechSynthesizer) {
        guard busy.remove(ObjectIdentifier(synthesizer)) != nil || synthesizer.isSpeaking else { return }
        synthesizer.stopSpeaking(at: .immediate)
    }

    private var synthesizer: AVSpeechSynthesizer { Self.lineSynthesizer }
    private var current: AVSpeechUtterance?

    func speak(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        stop()

        let utterance = AVSpeechUtterance(string: trimmed)
        Self.configure(utterance, rate: rate)
        current = utterance
        // Shared, so whoever is speaking now hears about the words
        Self.relay.owner = self
        if synthesizer.delegate == nil { synthesizer.delegate = Self.relay }
        if AppAudioSession.currentMode() == .playback {
            Self.say(utterance, on: synthesizer)
        } else {
            // Wait for the audio session off-main-thread when switching back from `.record` or `.ambient`,
            // so the engineer's voice cannot be cut off or misrouted mid-sentence.
            Task { @MainActor in
                await Self.ensurePlaybackSession()
                if self.current === utterance { Self.say(utterance, on: self.synthesizer) }
            }
        }
    }

    func stop() {
        current = nil
        // An utterance still waiting to start is not yet "speaking" and would otherwise play on: `silence` covers it
        Self.silence(synthesizer)
    }

    // MARK: - Voice search

    /// Male Indian English first (en-IN), then other male English; within each, premium before enhanced before the rest.
    /// Install "Rishi" in Settings > Accessibility > Spoken Content > Voices (Enhanced or Premium) for the most natural sound.
    static func bestVoice() -> AVSpeechSynthesisVoice? {
        let all = AVSpeechSynthesisVoice.speechVoices()
        func quality(_ voice: AVSpeechSynthesisVoice) -> Int {
            switch voice.quality {
            case .premium: 2
            case .enhanced: 1
            default: 0
            }
        }
        func score(_ voice: AVSpeechSynthesisVoice) -> (Int, Int, Int, String) {
            let indian = voice.language == "en-IN" ? 2 : (voice.language.hasPrefix("en") ? 1 : 0)
            let male = voice.gender == .male ? 1 : 0
            return (indian * 2 + male, quality(voice), voice.name == "Rishi" ? 1 : 0, voice.name)
        }
        let english = all.filter { $0.language.hasPrefix("en") }
        let indianMale = english.filter { $0.language == "en-IN" && $0.gender == .male }
        let pool = !indianMale.isEmpty ? indianMale : (english.filter { $0.gender == .male }.isEmpty ? english : english.filter { $0.gender == .male })
        return pool.max { score($0) < score($1) }
    }

    // MARK: - Audio session

    /// Configures `.playback` off the main thread whenever the session isn't already in `.playback`
    /// (for example after `LiveSpeechRecorder` switched it to `.record`).
    private static func ensurePlaybackSession() async {
        guard AppAudioSession.currentMode() != .playback else { return }
        await Task.detached(priority: .userInitiated) {
            try? AppAudioSession.applyBlocking(.playback)
        }.value
    }

    // MARK: - Events from the relay

    fileprivate func willSpeak(_ spoken: ObjectIdentifier, range: NSRange) {
        guard let current, spoken == ObjectIdentifier(current) else { return }
        onWord?(range)
    }

    fileprivate func ended(_ spoken: ObjectIdentifier) {
        guard let current, spoken == ObjectIdentifier(current) else { return }
        self.current = nil
        onFinish?()
    }
}

/// See `VoiceEngineService.relay`.
@MainActor
private final class SpeechRelay: NSObject, AVSpeechSynthesizerDelegate {
    weak var owner: VoiceEngineService?

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance) {
        let spoken = ObjectIdentifier(utterance)
        Task { @MainActor in self.owner?.willSpeak(spoken, range: characterRange) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let spoken = ObjectIdentifier(utterance)
        Task { @MainActor in self.owner?.ended(spoken) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let spoken = ObjectIdentifier(utterance)
        Task { @MainActor in self.owner?.ended(spoken) }
    }
}
