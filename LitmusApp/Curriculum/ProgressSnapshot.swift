//
//  ProgressSnapshot.swift
//  A small, Foundation-only summary of a learner's progress, for the iCloud backup (see CloudBackup.swift).
//  It holds profiles, per-concept status, coins, goal and study days. It never holds transcripts, answers or
//  review notes: the child's own words stay on the device. Everything here is pure (no UIKit, SwiftData or
//  iCloud), so encoding, decoding and the merge rules can be tested on their own.
//

import Foundation

nonisolated struct ConceptSnapshot: Codable, Equatable, Sendable {
    var conceptId: String
    var status: String
    var isProvisional: Bool
    var needsReview: Bool
    var revisitLater: Bool
    var everMastered: Bool
    var pendingRevisit: Bool
    var attempts: Int
    var lastAttemptAt: Date
}

/// What one study day held (topic names and counts only).
nonisolated struct DaySnapshot: Codable, Equatable, Sendable {
    var topics: [String] = []
    var explained: [String] = []
    var minutes: Double?
    var goal: Int?
    var goalMet: Bool?

    /// How much the day shows, to pick the fuller of two copies of the same day.
    var weight: Double { Double(explained.count) * 1_000 + Double(topics.count) + (minutes ?? 0) / 1_000 }
}

nonisolated struct ProfileSnapshot: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    /// "" for the first profile; it names the profile's own progress store and settings suffix.
    var storageKey: String
    var name: String
    var grade: String
    var nationality: String
    var curriculum: String
    var about: String
    var dailyGoal: Int
    var avatar: Int
    var monogramSeed: Int?

    var coins: Int?
    var freezesAvailable: Int
    var frozenDays: [String]
    var freezeMilestone: Int
    var dayLog: [String: DaySnapshot]
    var concepts: [ConceptSnapshot]

    /// When this profile's contents last changed. The newer copy wins for the settings and coins.
    var modifiedAt: Date

    /// True for a profile nobody has used: no name, no concepts, no study days.
    var isBlank: Bool {
        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && concepts.isEmpty && dayLog.isEmpty
    }

    /// Everything except `modifiedAt`, to tell whether anything changed since the last backup.
    fileprivate var content: ProfileSnapshot {
        var copy = self
        copy.modifiedAt = .distantPast
        return copy
    }
}

nonisolated struct ProgressSnapshot: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version = ProgressSnapshot.currentVersion
    var savedAt: Date
    var activeProfileID: UUID?
    var profiles: [ProfileSnapshot]

    var conceptCount: Int { profiles.reduce(0) { $0 + $1.concepts.count } }
    /// A snapshot with no real learner in it is never worth saving over a real one.
    var isBlank: Bool { profiles.allSatisfy(\.isBlank) }

    // MARK: Encoding

    /// Compact JSON, then zlib: roughly 20 KB for a year of study. iCloud's key-value store holds 1 MB in all.
    static let maxEncodedBytes = 700_000

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        var candidate = self
        // Over the limit: drop the oldest study days first. Progress on concepts is never dropped.
        while true {
            let data = try (encoder.encode(candidate) as NSData).compressed(using: .zlib) as Data
            if data.count <= Self.maxEncodedBytes { return data }
            var trimmed = false
            for index in candidate.profiles.indices {
                if let oldest = candidate.profiles[index].dayLog.keys.min() {
                    candidate.profiles[index].dayLog[oldest] = nil
                    trimmed = true
                }
            }
            if !trimmed { throw CocoaError(.fileWriteOutOfSpace) }
        }
    }

    /// Nil when the data is damaged or comes from a newer version of the app than this one understands.
    static func decode(_ data: Data) -> ProgressSnapshot? {
        guard let raw = try? (data as NSData).decompressed(using: .zlib) as Data else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let snapshot = try? decoder.decode(ProgressSnapshot.self, from: raw),
              snapshot.version <= currentVersion else { return nil }
        return snapshot
    }

    // MARK: Change stamps

    /// Keeps each profile's old `modifiedAt` when nothing in it changed since the last backup, so a backup
    /// made today of unchanged data does not look newer than real changes made on another device.
    func stamped(previous: ProgressSnapshot?, now: Date) -> ProgressSnapshot {
        var result = self
        result.savedAt = now
        for index in result.profiles.indices {
            let profile = result.profiles[index]
            if let old = previous?.profiles.first(where: { $0.id == profile.id }), old.content == profile.content {
                result.profiles[index].modifiedAt = old.modifiedAt
            } else {
                result.profiles[index].modifiedAt = now
            }
        }
        return result
    }

    // MARK: Merge

    /// Combines this device's progress with a backup. Newer wins, and local progress is never lost to an older copy:
    /// - a concept takes whichever attempt is later; "ever mastered" is kept if either side has it; attempts never go down;
    /// - study days are joined, and a day present on both keeps the fuller record;
    /// - settings, coins and streak freezes come from the profile changed more recently (this device on a tie).
    /// One learner's study history removed (study days and streak freezes, as `clearStudyData` does on the device).
    /// Coins, topics and other learners stay. Merging keeps every study day either side has, so the backup must be
    /// cleared too or the history comes back.
    func clearingHistory(of id: UUID) -> ProgressSnapshot {
        var result = self
        for index in result.profiles.indices where result.profiles[index].id == id {
            result.profiles[index].dayLog = [:]
            result.profiles[index].frozenDays = []
            result.profiles[index].freezesAvailable = 0
            result.profiles[index].freezeMilestone = 0
        }
        return result
    }

    func merged(with remote: ProgressSnapshot) -> ProgressSnapshot {
        var profiles = self.profiles
        for var incoming in remote.profiles {
            if let index = Self.matchIndex(for: incoming, in: profiles) {
                profiles[index] = Self.merge(profiles[index], incoming)
            } else {
                // A different learner whose store name is taken here gets a store name of its own.
                if profiles.contains(where: { $0.storageKey == incoming.storageKey }) {
                    incoming.storageKey = "p" + incoming.id.uuidString.prefix(8).lowercased()
                }
                profiles.append(incoming)
            }
        }
        let active = profiles.contains { $0.id == activeProfileID } ? activeProfileID : remote.activeProfileID
        return ProgressSnapshot(savedAt: max(savedAt, remote.savedAt), activeProfileID: active, profiles: profiles)
    }

    /// The same learner: same id, or the same store name and name (a fresh install set up again before restoring).
    private static func matchIndex(for incoming: ProfileSnapshot, in profiles: [ProfileSnapshot]) -> Int? {
        if let index = profiles.firstIndex(where: { $0.id == incoming.id }) { return index }
        return profiles.firstIndex {
            $0.storageKey == incoming.storageKey
                && ($0.isBlank || $0.name.caseInsensitiveCompare(incoming.name) == .orderedSame)
        }
    }

    private static func merge(_ local: ProfileSnapshot, _ remote: ProfileSnapshot) -> ProfileSnapshot {
        // A blank local profile (nothing set up yet) simply takes the backup, under the backup's identity
        if local.isBlank { var taken = remote; taken.storageKey = local.storageKey; return taken }
        let remoteIsNewer = remote.modifiedAt > local.modifiedAt
        var result = remoteIsNewer ? remote : local
        result.id = local.id
        result.storageKey = local.storageKey
        result.modifiedAt = max(local.modifiedAt, remote.modifiedAt)
        result.concepts = mergeConcepts(local.concepts, remote.concepts)
        result.dayLog = mergeDays(local.dayLog, remote.dayLog)
        result.frozenDays = Array(Set(local.frozenDays).union(remote.frozenDays)).sorted()
        return result
    }

    private static func mergeConcepts(_ local: [ConceptSnapshot], _ remote: [ConceptSnapshot]) -> [ConceptSnapshot] {
        var byId = Dictionary(local.map { ($0.conceptId, $0) }, uniquingKeysWith: { first, _ in first })
        for incoming in remote {
            guard let mine = byId[incoming.conceptId] else { byId[incoming.conceptId] = incoming; continue }
            let incomingIsNewer = incoming.lastAttemptAt > mine.lastAttemptAt
                || (incoming.lastAttemptAt == mine.lastAttemptAt && incoming.attempts > mine.attempts)
            var winner = incomingIsNewer ? incoming : mine
            winner.everMastered = mine.everMastered || incoming.everMastered
            winner.attempts = max(mine.attempts, incoming.attempts)
            byId[incoming.conceptId] = winner
        }
        return byId.values.sorted { $0.conceptId < $1.conceptId }
    }

    private static func mergeDays(_ local: [String: DaySnapshot], _ remote: [String: DaySnapshot]) -> [String: DaySnapshot] {
        var result = local
        for (key, incoming) in remote {
            guard let mine = result[key] else { result[key] = incoming; continue }
            var best = incoming.weight > mine.weight ? incoming : mine
            best.topics = mine.topics + incoming.topics.filter { !mine.topics.contains($0) }
            best.explained = mine.explained + incoming.explained.filter { !mine.explained.contains($0) }
            best.goalMet = (mine.goalMet == true || incoming.goalMet == true) ? true : best.goalMet
            result[key] = best
        }
        return result
    }
}
