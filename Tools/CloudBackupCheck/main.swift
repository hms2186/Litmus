// Standalone check of the progress snapshot rules (no Xcode test target needed):
//   swiftc -o /tmp/cloudcheck LitmusApp/Curriculum/ProgressSnapshot.swift Tools/CloudBackupCheck/main.swift && /tmp/cloudcheck
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if !ok { failures += 1; print("FAIL (line \(line)): \(what)") }
}

let t0 = Date(timeIntervalSince1970: 1_800_000_000)
func at(_ days: Double) -> Date { t0.addingTimeInterval(days * 86_400) }
let pid = UUID()

func concept(_ id: String, _ status: String = "mastered", mastered: Bool = true, attempts: Int = 1, day: Double = 0) -> ConceptSnapshot {
    ConceptSnapshot(conceptId: id, status: status, isProvisional: false, needsReview: false, revisitLater: false,
                    everMastered: mastered, pendingRevisit: false, attempts: attempts, lastAttemptAt: at(day))
}
func profile(id: UUID = pid, key: String = "", name: String = "Asha", coins: Int = 10, modified: Double = 0,
             concepts: [ConceptSnapshot] = [], days: [String: DaySnapshot] = [:]) -> ProfileSnapshot {
    ProfileSnapshot(id: id, storageKey: key, name: name, grade: "Grade 10", nationality: "India", curriculum: "NCERT",
                    about: "", dailyGoal: 120, avatar: 1, monogramSeed: nil, coins: coins, freezesAvailable: 0,
                    frozenDays: [], freezeMilestone: 0, dayLog: days, concepts: concepts, modifiedAt: at(modified))
}
func snap(_ profiles: [ProfileSnapshot], saved: Double = 0) -> ProgressSnapshot {
    ProgressSnapshot(savedAt: at(saved), activeProfileID: profiles.first?.id, profiles: profiles)
}

// Encode / decode round trip, and bad data
let original = snap([profile(concepts: [concept("a"), concept("b", "partial", mastered: false, attempts: 3, day: 2)],
                             days: ["2026-12-01": DaySnapshot(topics: ["x"], explained: ["y"], minutes: 30, goal: 120, goalMet: false)])])
let data = try! original.encoded()
check(ProgressSnapshot.decode(data) == original, "round trip")
check(ProgressSnapshot.decode(Data([1, 2, 3])) == nil, "garbage rejected")
var future = original; future.version = 99
check(ProgressSnapshot.decode(try! future.encoded()) == nil, "newer version rejected")
check(!String(decoding: try! (data as NSData).decompressed(using: .zlib) as Data, as: UTF8.self).contains("transcript"), "no transcripts")

// Size: 3 profiles, 600 concepts each, a year of days stays far under 1 MB
let many = (0..<600).map { concept("ch\($0 / 10).c\($0)", day: Double($0)) }
let year = Dictionary(uniqueKeysWithValues: (0..<365).map { ("2026-\($0)", DaySnapshot(topics: ["Topic one", "Topic two"], explained: ["Topic one"], minutes: 40, goal: 120, goalMet: false)) })
let big = snap((0..<3).map { profile(id: UUID(), key: "p\($0)", concepts: many, days: year) })
check(try! big.encoded().count < 300_000, "big snapshot is small: \(try! big.encoded().count)")

// Merge: newer attempt wins, mastered is sticky, attempts never drop
let local = snap([profile(modified: 5, concepts: [concept("a", "partial", mastered: false, attempts: 4, day: 5), concept("only-local")])])
let remote = snap([profile(modified: 1, concepts: [concept("a", "mastered", mastered: true, attempts: 2, day: 1), concept("only-remote")])])
let m = local.merged(with: remote).profiles[0]
let a = m.concepts.first { $0.conceptId == "a" }!
check(a.status == "partial", "local newer status kept")
check(a.everMastered, "everMastered kept from either side")
check(a.attempts == 4, "attempts max")
check(m.concepts.count == 3, "union of concepts")

// Never overwrite local with older, in both directions it is symmetric on concepts
let m2 = remote.merged(with: local).profiles[0]
check(m2.concepts.first { $0.conceptId == "a" }!.status == "partial", "order does not matter for concepts")
// Settings and coins: newer profile wins
check(m.coins == 10 && local.merged(with: snap([profile(coins: 99, modified: 9)])).profiles[0].coins == 99, "newer coins win")
check(local.merged(with: snap([profile(coins: 99, modified: 1)])).profiles[0].coins == 10, "older coins do not win")
// Days: fuller wins, topics joined
let d1 = snap([profile(days: ["d": DaySnapshot(topics: ["x"], explained: [], minutes: 10)])])
let d2 = snap([profile(days: ["d": DaySnapshot(topics: ["y"], explained: ["y"], minutes: 5), "e": DaySnapshot()])])
let md = d1.merged(with: d2).profiles[0].dayLog
check(md["d"]?.explained == ["y"] && Set(md["d"]?.topics ?? []) == ["x", "y"] && md["e"] != nil, "days joined")

// A blank local profile takes the backup; a different learner with the same store name gets its own
let blank = snap([profile(id: UUID(), name: "")])
let taken = blank.merged(with: remote)
check(taken.profiles.count == 1 && taken.profiles[0].concepts.count == 2 && taken.profiles[0].name == "Asha", "blank takes backup")
let other = snap([profile(id: UUID(), key: "", name: "Ravi", concepts: [concept("z")], days: [:])])
let both = local.merged(with: other)
check(both.profiles.count == 2 && Set(both.profiles.map(\.storageKey)).count == 2, "store names stay unique")
check(local.merged(with: local) == local, "merge with itself is a no-op")

// Delete My Study History: the backup loses the days too, so merging cannot bring them back
let studied = snap([profile(concepts: [concept("a")], days: ["d": DaySnapshot(topics: ["x"], explained: ["x"], minutes: 10)]),
                    profile(id: UUID(), key: "p2", name: "Ravi", days: ["d": DaySnapshot()])])
let cleared = studied.clearingHistory(of: pid)
check(cleared.profiles[0].dayLog.isEmpty && cleared.profiles[0].coins == 10 && cleared.profiles[0].concepts.count == 1, "history cleared, coins and topics kept")
check(cleared.profiles[1] == studied.profiles[1], "other learners untouched")
check(snap([profile()]).merged(with: cleared).profiles[0].dayLog.isEmpty, "cleared history stays cleared")

// Stamps: unchanged content keeps its time
let first = original.stamped(previous: nil, now: at(10))
let same = original.stamped(previous: first, now: at(20))
check(same.profiles[0].modifiedAt == at(10), "unchanged keeps modifiedAt")
var changedOriginal = original; changedOriginal.profiles[0].coins = 3
check(changedOriginal.stamped(previous: first, now: at(20)).profiles[0].modifiedAt == at(20), "changed gets new modifiedAt")

print(failures == 0 ? "All checks passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
