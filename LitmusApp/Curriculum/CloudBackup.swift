//
//  CloudBackup.swift
//  Keeps a small summary of each learner's progress (ProgressSnapshot) in the learner's private iCloud, so it
//  survives deleting the app. It uses iCloud's key-value store, which needs only the iCloud key-value
//  entitlement (no CloudKit schema). Nothing is shared with anyone, and no transcripts are included.
//
//  Everything here degrades silently: with no iCloud account, iCloud turned off for Litmus, or the entitlement
//  missing from the build, backups simply do not happen and the Settings row says so.
//

import Foundation
import SwiftData
import Combine

@MainActor
final class CloudBackup: ObservableObject {
    static let shared = CloudBackup()

    enum Availability: Equatable { case available, noAccount }

    /// When the copy now in iCloud was written (nil: none).
    @Published private(set) var lastBackup: Date?
    @Published private(set) var availability: Availability = .noAccount
    /// A backup exists, and this iPad has no progress of its own yet: offered at first-time setup.
    @Published private(set) var offer: ProgressSnapshot?
    /// A short result for Settings ("Restored 12 topics"), cleared on the next action.
    @Published var message: String?

    private let store = NSUbiquitousKeyValueStore.default
    private let dataKey = "progress_snapshot_v1"
    private let lastStampedKey = "cloud_backup_last_stamped_v1"
    private var started = false
    private var pending: Task<Void, Never>?

    var hasBackup: Bool { lastBackup != nil }

    // MARK: Start

    func start() {
        guard !started else { return }
        started = true
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                                               object: store, queue: .main) { [weak self] _ in
            // Delivered on the main queue
            MainActor.assumeIsolated { self?.refresh() }
        }
        // Signing in to or out of iCloud
        NotificationCenter.default.addObserver(forName: .NSUbiquityIdentityDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        store.synchronize()
        refresh()
    }

    /// iCloud counts as available only with an account signed in AND the iCloud key-value entitlement in this build
    /// (a free developer team cannot sign it): without the entitlement `synchronize` returns false, so backup stays off.
    /// Nothing is written to find this out. A write here would reach the learner's other devices, which would check in
    /// turn and write back, round and round. The identity token is iCloud Drive's, so with iCloud Drive off this reads
    /// as unavailable; the key-value store itself offers no way to ask whether an account is signed in.
    private func probe() -> Availability {
        guard FileManager.default.ubiquityIdentityToken != nil else { return .noAccount }
        return store.synchronize() ? .available : .noAccount
    }

    /// Reads what iCloud holds now, and whether to offer a restore.
    func refresh() {
        availability = probe()
        let remote = fetchRemote()
        lastBackup = remote?.savedAt
        if let remote, !remote.isBlank, collectLocal().isBlank { offer = remote } else { offer = nil }
    }

    // MARK: Back up

    /// After a change: one backup a few seconds later, however many changes come before it.
    func scheduleBackup() {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            self?.backUpNow()
        }
    }

    /// Writes this iPad's progress, joined with what iCloud already holds so another device's work is not lost.
    /// A blank install never writes over a real backup.
    @discardableResult
    func backUpNow() -> Bool {
        pending?.cancel()
        availability = probe()
        guard availability == .available else { return false }
        let local = collectLocal()
        guard !local.isBlank else { return false }
        let previous = lastStamped()
        var snapshot = local.stamped(previous: previous, now: .now)
        if let remote = fetchRemote(), !remote.isBlank { snapshot = snapshot.merged(with: remote).stamped(previous: remote, now: .now) }
        guard let data = try? snapshot.encoded() else { return false }
        store.set(data, forKey: dataKey)
        guard store.synchronize() else { return false }
        saveLastStamped(snapshot)
        lastBackup = snapshot.savedAt
        offer = nil
        return true
    }

    // MARK: Restore

    /// Joins the iCloud copy into this iPad: newer wins, and nothing on this iPad is replaced by something older.
    @discardableResult
    func restore() -> Bool {
        store.synchronize()
        guard let remote = fetchRemote(), !remote.isBlank else {
            message = "There is no backup in iCloud yet."
            return false
        }
        let merged = collectLocal().merged(with: remote)
        apply(merged)
        let topics = merged.conceptCount
        message = "Restored \(merged.profiles.filter { !$0.isBlank }.count) learner\(merged.profiles.count == 1 ? "" : "s") and \(topics) topic\(topics == 1 ? "" : "s")."
        offer = nil
        _ = backUpNow()
        return true
    }

    // MARK: Delete

    /// A learner was deleted: their copy leaves iCloud too.
    func removeProfile(_ id: UUID) {
        // The last backup is also remembered on this device, with the learner in it, whether or not iCloud can be reached now
        if var last = lastStamped() {
            last.profiles.removeAll { $0.id == id }
            saveLastStamped(last)
        }
        guard var remote = fetchRemote() else { return }
        remote.profiles.removeAll { $0.id == id }
        if remote.activeProfileID == id { remote.activeProfileID = remote.profiles.first?.id }
        if remote.profiles.isEmpty { eraseCloudCopy(); return }
        guard let data = try? remote.encoded() else { return }
        store.set(data, forKey: dataKey)
        store.synchronize()
        saveLastStamped(remote)
        lastBackup = remote.savedAt
    }

    /// Delete My Study History: the learner's history leaves the iCloud copy too.
    func clearHistory(of id: UUID) {
        pending?.cancel()
        guard let remote = fetchRemote()?.clearingHistory(of: id), let data = try? remote.encoded() else { return }
        store.set(data, forKey: dataKey)
        store.synchronize()
        saveLastStamped(remote)
        lastBackup = remote.savedAt
    }

    /// Reset App: the iCloud copy is removed, so a later install starts empty.
    func eraseCloudCopy() {
        pending?.cancel()
        store.removeObject(forKey: dataKey)
        store.synchronize()
        UserDefaults.standard.removeObject(forKey: lastStampedKey)
        lastBackup = nil
        offer = nil
    }

    // MARK: Reading and writing this iPad's progress

    private func fetchRemote() -> ProgressSnapshot? {
        store.data(forKey: dataKey).flatMap(ProgressSnapshot.decode)
    }

    private func lastStamped() -> ProgressSnapshot? {
        UserDefaults.standard.data(forKey: lastStampedKey).flatMap(ProgressSnapshot.decode)
    }

    private func saveLastStamped(_ snapshot: ProgressSnapshot) {
        if let data = try? snapshot.encoded() { UserDefaults.standard.set(data, forKey: lastStampedKey) }
    }

    /// This iPad's learners as a snapshot (not yet stamped). Concept status comes from each learner's own progress store.
    func collectLocal() -> ProgressSnapshot {
        let profileStore = ProfileStore.shared
        profileStore.captureActive()
        let profiles = profileStore.profiles.map { profile -> ProfileSnapshot in
            let context = LitmusApp.container(for: profile.storageKey).mainContext
            let rows = (try? context.fetch(FetchDescriptor<ConceptProgress>())) ?? []
            let state = StudyProgressManager.storedState(namespace: profile.storageKey)
            return ProfileSnapshot(
                id: profile.id, storageKey: profile.storageKey, name: profile.name, grade: profile.grade,
                nationality: profile.nationality, curriculum: profile.curriculum, about: profile.about,
                dailyGoal: profile.dailyGoal, avatar: profile.avatar, monogramSeed: profile.monogramSeed,
                coins: state.coins, freezesAvailable: state.freezesAvailable, frozenDays: state.frozenDays,
                freezeMilestone: state.freezeMilestone,
                dayLog: state.dayLog.mapValues {
                    DaySnapshot(topics: $0.topics, explained: $0.explained, minutes: $0.minutes, goal: $0.goal, goalMet: $0.goalMet)
                },
                concepts: rows.map {
                    ConceptSnapshot(conceptId: $0.conceptId, status: $0.status, isProvisional: $0.isProvisional,
                                    needsReview: $0.needsReview, revisitLater: $0.revisitLater, everMastered: $0.everMastered,
                                    pendingRevisit: $0.pendingRevisit, attempts: $0.attempts, lastAttemptAt: $0.lastAttemptAt)
                },
                modifiedAt: .now)
        }
        return ProgressSnapshot(savedAt: .now, activeProfileID: profileStore.activeID, profiles: profiles)
    }

    /// Writes a merged snapshot into the progress stores, the settings and the learner list.
    private func apply(_ snapshot: ProgressSnapshot) {
        for profile in snapshot.profiles {
            let context = LitmusApp.container(for: profile.storageKey).mainContext
            let existing = (try? context.fetch(FetchDescriptor<ConceptProgress>())) ?? []
            var byId = Dictionary(existing.map { ($0.conceptId, $0) }, uniquingKeysWith: { first, _ in first })
            for concept in profile.concepts {
                let row: ConceptProgress
                if let found = byId[concept.conceptId] {
                    row = found
                } else {
                    row = ConceptProgress(conceptId: concept.conceptId, status: concept.status, isProvisional: concept.isProvisional,
                                          needsReview: concept.needsReview, revisitLater: concept.revisitLater,
                                          everMastered: concept.everMastered, attempts: concept.attempts, lastAttemptAt: concept.lastAttemptAt)
                    context.insert(row)
                    byId[concept.conceptId] = row
                }
                row.status = concept.status
                row.isProvisional = concept.isProvisional
                row.needsReview = concept.needsReview
                row.revisitLater = concept.revisitLater
                row.everMastered = concept.everMastered
                row.pendingRevisit = concept.pendingRevisit
                row.attempts = concept.attempts
                row.lastAttemptAt = concept.lastAttemptAt
            }
            try? context.save()
            StudyProgressManager.writeStoredState(
                .init(coins: profile.coins, freezesAvailable: profile.freezesAvailable, frozenDays: profile.frozenDays,
                      freezeMilestone: profile.freezeMilestone,
                      dayLog: profile.dayLog.mapValues {
                          DayRecord(topics: $0.topics, explained: $0.explained, minutes: $0.minutes, goal: $0.goal, goalMet: $0.goalMet)
                      }),
                namespace: profile.storageKey)
        }
        ProfileStore.shared.adopt(snapshot.profiles.map {
            LearnerProfile(id: $0.id, storageKey: $0.storageKey, name: $0.name, grade: $0.grade, nationality: $0.nationality,
                           curriculum: $0.curriculum, about: $0.about, dailyGoal: $0.dailyGoal, avatar: $0.avatar,
                           monogramSeed: $0.monogramSeed)
        }, activeID: snapshot.activeProfileID)
        StudyProgressManager.shared.reloadFromStorage()
    }
}
