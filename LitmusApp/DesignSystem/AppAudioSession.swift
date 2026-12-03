//
//  AppAudioSession.swift
//  Changes the shared audio session off the main thread. AVAudioSession's setCategory and setActive can block for a
//  moment, and on the main thread that is a hang risk and a stutter in the UI, so every part of the app goes through here.
//

import AVFoundation

nonisolated enum AppAudioSession {
    enum Mode: Sendable, Equatable {
        /// Short effects that follow the silent switch and mix with other audio.
        case ambient
        /// Spoken lines and narration.
        case playback
        /// Recording the learner's voice, with the speaker as output.
        case record
    }

    private static let lock = NSLock()
    private nonisolated(unsafe) static var activeMode: Mode?

    static func currentMode() -> Mode? {
        lock.lock()
        defer { lock.unlock() }
        return activeMode
    }

    static func invalidateIfRecording() {
        lock.lock()
        if activeMode == .record { activeMode = nil }
        lock.unlock()
    }

    /// Applies the session settings; safe to call from any thread, but blocks the caller, so never from the main thread.
    static func applyBlocking(_ mode: Mode) throws {
        lock.lock()
        defer { lock.unlock() }
        guard activeMode != mode else { return }
        let session = AVAudioSession.sharedInstance()
        switch mode {
        case .ambient:
            try session.setCategory(.ambient, options: [.mixWithOthers])
            try session.setActive(true)
        case .playback:
            try session.setCategory(.playback, mode: .spokenAudio, options: [.mixWithOthers])
            try session.setActive(true)
        case .record:
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        }
        activeMode = mode
    }

    /// Ensures an active output session for short UI/SFX sounds without downgrading an active `.playback` session.
    static func ensureEffectSessionBlocking() throws {
        lock.lock()
        let current = activeMode
        lock.unlock()
        if current == .ambient || current == .playback { return }
        try applyBlocking(.ambient)
    }

    /// The same, off the main thread. Throws what the session throws.
    static func apply(_ mode: Mode) async throws {
        if currentMode() == mode { return }
        try await Task.detached(priority: .userInitiated) { try applyBlocking(mode) }.value
    }

    static func ensureEffectSession() async throws {
        let current = currentMode()
        if current == .ambient || current == .playback { return }
        try await Task.detached(priority: .userInitiated) { try ensureEffectSessionBlocking() }.value
    }
}
