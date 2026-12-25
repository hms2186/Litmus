//
//  Delete Profile and Reset App, checked with the app's own ProfileStore, StudyProgressManager, CloudBackup and SwiftData stores.
//  Built and run on a simulator by Tools/run_delete_profile_check.sh. Only iCloud is a stand-in (FakeCloud.swift).
//

import Foundation
import SwiftData

var failures = 0, checks = 0
func check(_ ok: Bool, _ what: String) {
    checks += 1
    if !ok { failures += 1 }
    print("\(ok ? "ok  " : "FAIL") \(what)")
}

let defaults = UserDefaults.standard
let domain = Bundle.main.bundleIdentifier!
let profiles = ProfileStore.shared
let progress = StudyProgressManager.shared
let cloud = CloudBackup.shared
let secret = "SPOKEN-ANSWER", note = "REVIEW-NOTE"

/// Study as the app records it: coins, minutes, a session with a review note, an unfinished one, and answers in the store.
func study(_ profile: LearnerProfile) {
    let tag = "Topic of \(profile.name)"
    progress.startNewLap()
    progress.awardLapCoin("HALF")
    progress.recordSession(studiedSeconds: 7_800, topic: tag, chapter: "Chapter", subject: "Science")
    progress.recordExplanation(seconds: 60, topic: tag, chapter: "Chapter", subject: "Science")
    progress.noteExplanationResult(topic: tag, reviewNote: note)
    progress.leaveSessionOpen(topic: tag, chapter: "Chapter", subject: "Science", focusDone: true)
    let context = LitmusApp.container(for: profile.storageKey).mainContext
    context.insert(ConceptProgress(conceptId: tag, status: "mastered", isProvisional: false, needsReview: false, revisitLater: false,
                                   everMastered: true, attempts: 2, lastAttemptAt: .now))
    context.insert(AttemptRecord(attemptId: UUID(), conceptId: tag, conceptHash: "h", outcome: "mastered", passedWeight: 1,
                                 scoredWeight: 1, rounds: 1, createdAt: .now))
    context.insert(ProvisionalRecord(attemptId: UUID(), conceptId: tag, conceptHash: "h", schemaRevision: 1, evaluatorVersion: "m4.1",
                                     transcripts: [secret], results: Data(), createdAt: .now))
    try! context.save()
}

/// Everything saved under one learner's storage key.
func saved(_ key: String) -> [String: NSObject] {
    let all = (defaults.persistentDomain(forName: domain) ?? [:]).filter { $0.key.hasPrefix("f1_") }
    return all.filter { key.isEmpty ? $0.key.range(of: "_p[0-9a-f]{8}$", options: .regularExpression) == nil : $0.key.hasSuffix("_" + key) }
        .compactMapValues { value in
            // JSON is compared by what it says: the order of its keys changes each time it is saved
            (value as? Data).flatMap { try? JSONSerialization.jsonObject(with: $0) as? NSObject } ?? value as? NSObject
        }
}
func rows(_ key: String) -> [Int] {
    let context = ModelContext(LitmusApp.container(for: key))
    return [try! context.fetchCount(FetchDescriptor<ConceptProgress>()), try! context.fetchCount(FetchDescriptor<AttemptRecord>()),
            try! context.fetchCount(FetchDescriptor<ProvisionalRecord>())]
}
/// The saved settings anywhere in this app that still name a learner's topic (JSON is stored as data, the last backup compressed).
func mentions(_ text: String) -> [String] {
    (defaults.persistentDomain(forName: domain) ?? [:]).compactMap { key, value in
        var plain = "\(value)"
        if let data = value as? Data {
            plain = String(decoding: data, as: UTF8.self)
            if let raw = try? (data as NSData).decompressed(using: .zlib) as Data { plain += String(decoding: raw, as: UTF8.self) }
        }
        return plain.contains(text) ? key : nil
    }
}
func inCloud() -> ProgressSnapshot? {
    NSUbiquitousKeyValueStore.default.data(forKey: "progress_snapshot_v1").flatMap(ProgressSnapshot.decode)
}
func cloudText() -> String {
    guard let data = NSUbiquitousKeyValueStore.default.data(forKey: "progress_snapshot_v1"),
          let raw = try? (data as NSData).decompressed(using: .zlib) as Data else { return "" }
    return String(decoding: raw, as: UTF8.self)
}
func expectGone(_ p: LearnerProfile, _ who: String) {
    check(!profiles.profiles.contains { $0.id == p.id }, "\(who): off the profile list")
    check(saved(p.storageKey).isEmpty, "\(who): coins, streaks, minutes and sessions removed \(saved(p.storageKey).keys.sorted())")
    check(rows(p.storageKey) == [0, 0, 0], "\(who): answer records removed \(rows(p.storageKey))")
    check(mentions("Topic of \(p.name)").isEmpty, "\(who): named nowhere in the app's settings \(mentions("Topic of \(p.name)"))")
    check(inCloud()?.profiles.contains { $0.id == p.id } != true && !cloudText().contains("Topic of \(p.name)"), "\(who): out of the iCloud summary")
}
func add(_ name: String) -> LearnerProfile {
    profiles.add(name: name, grade: "Grade 8", nationality: "India", curriculum: "NCERT")
    study(profiles.active)
    return profiles.active
}

@MainActor func run() {
    // Three learners, each with study of their own, all backed up
    defaults.set("First", forKey: "learner_name")
    profiles.captureActive()
    let first = profiles.active
    check(first.storageKey.isEmpty, "setup: the first profile uses the plain names")
    study(first)
    let second = add("Second"), third = add("Third")
    check(cloud.backUpNow() && inCloud()?.profiles.count == 3, "setup: three learners backed up")
    check(!cloudText().contains(secret) && !cloudText().contains(note), "the iCloud summary holds no spoken answers and no review notes")
    let sample = (try! JSONSerialization.jsonObject(with: Data(cloudText().utf8)) as! [String: Any])["profiles"] as! [[String: Any]]
    print("     iCloud fields, profile: \(sample[0].keys.sorted())")
    print("     iCloud fields, topic:   \((sample[0]["concepts"] as! [[String: Any]])[0].keys.sorted())")
    print("     iCloud fields, day:     \((sample[0]["dayLog"] as! [String: [String: Any]]).values.first!.keys.sorted())")

    if CommandLine.arguments.contains("first-in-use") {
        // The first profile deleted from About You, while it is the one in use
        profiles.switchTo(first.id)
        let before = (saved(second.storageKey), saved(third.storageKey))
        profiles.deleteActive()
        expectGone(first, "first, in use")
        check(profiles.activeID == second.id && progress.sessions.first?.topic == "Topic of Second", "the app moved to the second learner")
        check(saved(second.storageKey) == before.0 && saved(third.storageKey) == before.1, "the others' coins, streaks, minutes and sessions are identical")
        check(rows(second.storageKey) == [1, 1, 1] && rows(third.storageKey) == [1, 1, 1], "the others' answers are all there")
    } else {
        // (a) a profile that is not the first
        var firstBefore = saved(first.storageKey), thirdBefore = saved(third.storageKey)
        profiles.delete(second)
        expectGone(second, "(a) second")
        check(saved(first.storageKey) == firstBefore && rows("") == [1, 1, 1], "(a) first learner untouched")
        check(saved(third.storageKey) == thirdBefore && rows(third.storageKey) == [1, 1, 1], "(a) third learner untouched")
        check(inCloud()?.profiles.count == 2, "(a) the others stay in the iCloud summary")

        // (b) the first profile, while another remains
        firstBefore = [:]; thirdBefore = saved(third.storageKey)
        let coins = progress.coins, sessions = progress.sessions
        profiles.delete(first)
        expectGone(first, "(b) first")
        check(saved(third.storageKey) == thirdBefore && rows(third.storageKey) == [1, 1, 1], "(b) third learner untouched")
        check(progress.coins == coins && progress.sessions == sessions && profiles.activeID == third.id, "(b) what is on screen did not change")
        check(cloud.backUpNow() && inCloud()?.profiles.map(\.id) == [third.id], "(c) the next backup does not bring a deleted learner back")
        check(cloud.restore() && profiles.profiles.map(\.id) == [third.id], "(c) nor does a restore")

        // What Delete My Study History does to the iCloud summary today (reported, not judged)
        progress.clearStudyData()
        check(progress.dayLog.isEmpty && progress.sessions.isEmpty, "Delete My Study History: cleared on the device")
        cloud.backUpNow()
        print("     after Delete My Study History, study days still in iCloud: \(inCloud()?.profiles.first?.dayLog.count ?? 0)")
        _ = cloud.restore()
        print("     and back on the device after a restore: \(progress.dayLog.count)")

        // (c) Reset App
        profiles.resetAll()
        check(inCloud() == nil, "(c) Reset App: the iCloud summary is removed")
        check(rows("") == [0, 0, 0] && rows(third.storageKey) == [0, 0, 0], "(c) Reset App: every answer store is empty")
        check(mentions("Topic of").isEmpty && mentions("Third").isEmpty, "(c) Reset App: no learner is named in the app's settings")
        check(profiles.profiles.count == 1 && profiles.active.name.isEmpty, "(c) Reset App: one blank profile")
    }
}

MainActor.assumeIsolated { run() }
defaults.removePersistentDomain(forName: domain)
print(failures == 0 ? "PASS \(checks) checks" : "FAILED \(failures) of \(checks)")
exit(failures == 0 ? 0 : 1)
