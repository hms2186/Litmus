//
//  StartLightsSound.swift
//  The sounds of the start lights: a clean beep as each light comes on, rising a little with each one, and a single
//  rising rush when the lights go out. They are made here as tones, so the app needs no audio files, and they follow the
//  Sound Effects switch in Settings.
//

import AVFoundation

@MainActor
final class StartLightsSound {
    static let shared = StartLightsSound()

    private let engine = SFXEngine()
    private let sampleRate = 48_000.0

    private var enabled: Bool {
        UserDefaults.standard.object(forKey: EngineerVoice.soundSettingKey) as? Bool ?? true
    }

    /// Pre-warms the audio session and decodes the start lights MP3 off the main thread
    /// so light 1 starts with zero lag and zero main-thread blocking.
    func prepareSequence() async {
        guard enabled else {
            await withCheckedContinuation { continuation in
                engine.prepareSessionOnly { continuation.resume() }
            }
            return
        }
        let url = Bundle.main.url(forResource: "LightsOut", withExtension: "mp3")
        await withCheckedContinuation { continuation in
            engine.prepareSequence(url: url) {
                continuation.resume()
            }
        }
    }

    /// Light number 1...5: each beep a little higher than the one before.
    func light(_ number: Int) {
        guard enabled, let data = tone(frequency: 740 + Double(number) * 70, duration: 0.16, volume: 0.55) else { return }
        engine.play(data: data, preferAmbient: true)
    }

    /// The recorded start sequence (LightsOut.mp3): five beeps, one a second, with 3 s of silence in front that is skipped.
    /// Played alongside the five lights. False when the file is missing (the lights then use the tones above).
    @discardableResult
    func startSequence() -> Bool {
        guard let url = Bundle.main.url(forResource: "LightsOut", withExtension: "mp3") else { return false }
        guard enabled else { return true }
        engine.startSequence(url: url)
        return true
    }

    func stopSequence() {
        engine.stopSequence()
    }

    /// The radio click-in heard on opening the Explain screen (f1_radio_notification.mp3).
    func radioNotification() {
        guard enabled, let url = Bundle.main.url(forResource: "f1_radio_notification", withExtension: "mp3") else { return }
        engine.playFile(url: url, volume: 0.8, preferAmbient: false)
    }

    // MARK: Making the tones

    private func tone(frequency: Double, duration: Double, volume: Double) -> Data? {
        wave(duration: duration) { t, progress in
            let envelope = min(1, progress / 0.08) * min(1, (1 - progress) / 0.35)
            return sin(2 * .pi * frequency * t) * envelope * volume
        }
    }

    /// 16-bit mono PCM in a WAV container
    private func wave(duration: Double, sample: (Double, Double) -> Double) -> Data? {
        let count = Int(duration * sampleRate)
        var pcm = Data(capacity: count * 2)
        for index in 0..<count {
            let t = Double(index) / sampleRate
            let value = Int16(max(-1, min(1, sample(t, Double(index) / Double(count)))) * Double(Int16.max))
            withUnsafeBytes(of: value.littleEndian) { pcm.append(contentsOf: $0) }
        }
        var header = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { header.append(contentsOf: $0) } }
        header.append("RIFF".data(using: .ascii)!); append(UInt32(36 + pcm.count))
        header.append("WAVEfmt ".data(using: .ascii)!); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(sampleRate)); append(UInt32(sampleRate) * 2); append(UInt16(2)); append(UInt16(16))
        header.append("data".data(using: .ascii)!); append(UInt32(pcm.count))
        return header + pcm
    }
}

/// Runs all `AVAudioPlayer` creation, preparation, playback, and delegate cleanup on a dedicated serial background
/// queue so CoreAudio / AudioQueue route setup never blocks `@MainActor` and active players are never freed early.
private nonisolated final class SFXEngine: NSObject, AVAudioPlayerDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "dev.Mohith.Litmus.sfx", qos: .userInitiated)
    private var players: [ObjectIdentifier: AVAudioPlayer] = [:]
    private weak var sequencePlayer: AVAudioPlayer?
    private var preparedSequence: AVAudioPlayer?

    func prepareSessionOnly(completion: @escaping @Sendable () -> Void) {
        queue.async {
            try? AppAudioSession.applyBlocking(.ambient)
            completion()
        }
    }

    func prepareSequence(url: URL?, completion: @escaping @Sendable () -> Void) {
        queue.async {
            try? AppAudioSession.applyBlocking(.ambient)
            if self.preparedSequence == nil, let url, let player = try? AVAudioPlayer(contentsOf: url) {
                player.delegate = self
                player.volume = 0.9
                player.prepareToPlay()
                player.currentTime = 3.0
                player.prepareToPlay()
                self.preparedSequence = player
            }
            completion()
        }
    }

    func startSequence(url: URL) {
        queue.async {
            self.stopSequenceLocked()
            try? AppAudioSession.applyBlocking(.ambient)
            let player: AVAudioPlayer
            if let prewarmed = self.preparedSequence {
                self.preparedSequence = nil
                player = prewarmed
            } else {
                guard let fresh = try? AVAudioPlayer(contentsOf: url) else { return }
                fresh.delegate = self
                fresh.volume = 0.9
                fresh.prepareToPlay()
                fresh.currentTime = 3.0
                fresh.prepareToPlay()
                player = fresh
            }
            self.sequencePlayer = player
            self.players[ObjectIdentifier(player)] = player
            _ = player.play()
        }
    }

    func stopSequence() {
        queue.async {
            self.stopSequenceLocked()
        }
    }

    func playFile(url: URL, volume: Float, preferAmbient: Bool) {
        queue.async {
            if preferAmbient {
                try? AppAudioSession.applyBlocking(.ambient)
            } else {
                try? AppAudioSession.ensureEffectSessionBlocking()
            }
            guard let player = try? AVAudioPlayer(contentsOf: url) else { return }
            player.delegate = self
            player.volume = volume
            player.prepareToPlay()
            self.players[ObjectIdentifier(player)] = player
            _ = player.play()
        }
    }

    func play(data: Data, preferAmbient: Bool) {
        queue.async {
            if preferAmbient {
                try? AppAudioSession.applyBlocking(.ambient)
            } else {
                try? AppAudioSession.ensureEffectSessionBlocking()
            }
            guard let player = try? AVAudioPlayer(data: data) else { return }
            player.delegate = self
            player.prepareToPlay()
            self.players[ObjectIdentifier(player)] = player
            _ = player.play()
        }
    }

    private func stopSequenceLocked() {
        if let sequencePlayer {
            sequencePlayer.stop()
            players.removeValue(forKey: ObjectIdentifier(sequencePlayer))
            self.sequencePlayer = nil
        }
        preparedSequence = nil
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let key = ObjectIdentifier(player)
        queue.async {
            if self.sequencePlayer === player { self.sequencePlayer = nil }
            self.players.removeValue(forKey: key)
        }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) {
        let key = ObjectIdentifier(player)
        queue.async {
            if self.sequencePlayer === player { self.sequencePlayer = nil }
            self.players.removeValue(forKey: key)
        }
    }
}
