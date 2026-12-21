//
//  StudyProgressManager.swift
//  The single store for what a study session earns and records:
//  - coins: 10 to start; a focus lap gives 1 at each of its three checkpoints,
//    and hints are paid for with coins;
//  - study minutes for the week (the daily goal), written when a session is done;
//  - streaks: a day counts once its daily goal of study time has been filled.
//

import SwiftUI
import Combine

/// One finished focus session, shown in About You.
public struct StudySession: Codable, Identifiable, Hashable {
    public var id = UUID()
    public var topic: String
    public var chapter: String
    public var subject: String
    public var date: Date
    public var seconds: Int
    /// What to work on, when the explanation after the session needed more.
    public var reviewNote: String?
}

/// A session that was begun and not finished: it ends when the topic's explanation reaches its summary.
public struct IncompleteSession: Codable, Hashable {
    public var topic: String
    public var chapter: String
    public var subject: String
    /// The focus time was done, so what is left is the explanation
    public var focusDone: Bool
}

/// What one calendar day held: every topic studied (a focus session or an explanation) and the concepts explained.
public struct DayRecord: Codable, Hashable {
    public var topics: [String] = []
    /// Topics explained that day; each one is a concept completed, and five make the brightest heatmap square.
    public var explained: [String] = []
    /// Minutes studied that day, and the daily goal that applied. A past day keeps its goal, so changing the goal
    /// later neither takes a flame away nor adds one. Nil on records made before these were kept.
    public var minutes: Double?
    public var goal: Int?
    public var goalMet: Bool?
}

public final class StudyProgressManager: ObservableObject {
    public static let shared = StudyProgressManager()

    public static let startingCoins = 10
    public static let hintCost = 3

    // MARK: - Published state
    @Published public private(set) var coins: Int
    @Published public private(set) var weeklyStreaks: [Bool]            // [S, M, T, W, Th, F, Sa]
    @Published public private(set) var dailyStudyMinutes: [Double]      // [S, M, T, W, Th, F, Sa]
    @Published public private(set) var sessions: [StudySession]
    /// Per day history (keys "yyyy-MM-dd"), kept for a year and a bit: the heatmap and the calendar read it.
    @Published public private(set) var dayLog: [String: DayRecord] = [:]
    /// The session left unfinished, if any (Home offers to continue it).
    @Published public private(set) var incompleteSession: IncompleteSession?
    /// Streak freezes in hand: one is earned for every 7 days in a row, and one is used on its own when a day is missed.
    @Published public private(set) var freezesAvailable = 0
    /// Days a freeze kept the streak alive.
    @Published public private(set) var frozenDays: Set<String> = []
    /// How many full weeks of streak have already earned their freeze.
    private var freezeMilestone = 0

    public static let conceptsForFullHeat = 5
    public static let maxFreezes = 2

    public static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    public func record(for date: Date) -> DayRecord? { dayLog[Self.dayKey(date)] }
    /// Concepts explained on that day.
    public func concepts(on date: Date) -> Int { dayLog[Self.dayKey(date)]?.explained.count ?? 0 }
    public func isFrozen(_ date: Date) -> Bool { frozenDays.contains(Self.dayKey(date)) }

    // MARK: - The daily goal, day by day

    private static var currentGoal: Int {
        max(1, UserDefaults.standard.object(forKey: "learner_daily_goal_minutes") as? Int ?? 120)
    }

    /// Filled when the minutes, rounded as they are shown, reach the goal
    private static func fills(_ minutes: Double, _ goal: Int) -> Bool { minutes > 0 && minutes.rounded() >= Double(goal) }

    /// The minutes studied on a day against its goal. Today follows the goal as it is set now.
    public func goalProgress(on date: Date) -> (minutes: Double, goal: Int, met: Bool) {
        let record = dayLog[Self.dayKey(date)]
        let minutes = record?.minutes ?? 0
        if Calendar.current.isDateInToday(date) {
            return (minutes, Self.currentGoal, Self.fills(minutes, Self.currentGoal))
        }
        return (minutes, record?.goal ?? Self.currentGoal, record?.goalMet ?? false)
    }

    public var goalMetToday: Bool { goalProgress(on: Date()).met }

    /// Keeps today's minutes with the goal that applies to them
    private func logToday(addingMinutes added: Double) {
        let key = Self.dayKey(Date())
        var record = dayLog[key] ?? DayRecord()
        let minutes = (record.minutes ?? 0) + added
        record.minutes = minutes
        record.goal = Self.currentGoal
        record.goalMet = Self.fills(minutes, Self.currentGoal)
        dayLog[key] = record
    }

    /// The daily goal was changed: today is judged against the new one. Earlier days stay as they were.
    public func dailyGoalChanged() {
        if dayLog[Self.dayKey(Date())]?.minutes != nil { logToday(addingMinutes: 0) }
        syncFreezeAward()
        refreshStreakRow()
    }

    /// This week's minutes were kept before days carried their own: they move into the day log once
    private func adoptWeekMinutes() {
        let calendar = Calendar(identifier: .gregorian)
        guard let start = calendar.dateInterval(of: .weekOfYear, for: Date())?.start else { return }
        for (index, minutes) in dailyStudyMinutes.enumerated() where minutes > 0 {
            guard let day = calendar.date(byAdding: .day, value: index, to: start) else { continue }
            let key = Self.dayKey(day)
            var record = dayLog[key] ?? DayRecord()
            guard record.minutes == nil else { continue }
            record.minutes = minutes
            record.goal = Self.currentGoal
            record.goalMet = Self.fills(minutes, Self.currentGoal)
            dayLog[key] = record
        }
    }

    /// A streak day is a day on which the daily goal was filled
    private func holdsStreak(_ day: Date) -> Bool { goalProgress(on: day).met }

    /// Consecutive streak days ending today (or yesterday), across weeks. A day a freeze covered keeps the streak going without adding to it.
    public var streakDays: Int {
        let calendar = Calendar.current
        func held(_ day: Date) -> Bool { holdsStreak(day) || frozenDays.contains(Self.dayKey(day)) }
        var day = calendar.startOfDay(for: Date())
        if !held(day) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day), held(yesterday) else { return 0 }
            day = yesterday
        }
        var count = 0
        while held(day) {
            if holdsStreak(day) { count += 1 }
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    /// One badge per full week of streak days.
    public var badgesCount: Int { streakDays / 7 }

    // One award per checkpoint per lap
    private var awardedKeys: Set<String> = []
    private var currentLapId = UUID().uuidString

    private enum Key {
        static let coins = "f1_coin_balance_v3"
        static let streaks = "f1_weekly_streaks_v3"
        static let minutes = "f1_daily_study_minutes_v3"
        static let weekStart = "f1_progress_week_start_v3"
        static let sessions = "f1_sessions_v3"
        static let dayLog = "f1_day_log_v1"
        static let freezes = "f1_streak_freezes_v1"
        static let frozen = "f1_frozen_days_v1"
        static let milestone = "f1_freeze_milestone_v1"
        static let incomplete = "f1_incomplete_session_v1"
    }

    /// Which learner's data is loaded: empty for the first profile (the keys it has always used), else a suffix.
    private var namespace = ""

    private func k(_ base: String) -> String { namespace.isEmpty ? base : base + "_" + namespace }

    private init() {
        sessions = []
        coins = Self.startingCoins
        weeklyStreaks = Array(repeating: false, count: 7)
        dailyStudyMinutes = Array(repeating: 0, count: 7)
        load()
    }

    private func load() {
        let defaults = UserDefaults.standard
        sessions = (defaults.data(forKey: k(Key.sessions)).flatMap { try? JSONDecoder().decode([StudySession].self, from: $0) }) ?? []
        coins = defaults.object(forKey: k(Key.coins)) == nil ? Self.startingCoins : defaults.integer(forKey: k(Key.coins))
        weeklyStreaks = defaults.array(forKey: k(Key.streaks)) as? [Bool] ?? Array(repeating: false, count: 7)
        dailyStudyMinutes = defaults.array(forKey: k(Key.minutes)) as? [Double] ?? Array(repeating: 0, count: 7)
        if weeklyStreaks.count != 7 { weeklyStreaks = Array(repeating: false, count: 7) }
        if dailyStudyMinutes.count != 7 { dailyStudyMinutes = Array(repeating: 0, count: 7) }
        dayLog = defaults.data(forKey: k(Key.dayLog)).flatMap { try? JSONDecoder().decode([String: DayRecord].self, from: $0) } ?? [:]
        if dayLog.isEmpty { for record in sessions { addTopic(record.topic, explained: false, on: record.date) } }
        freezesAvailable = defaults.integer(forKey: k(Key.freezes))
        frozenDays = Set(defaults.stringArray(forKey: k(Key.frozen)) ?? [])
        freezeMilestone = defaults.integer(forKey: k(Key.milestone))
        incompleteSession = defaults.data(forKey: k(Key.incomplete)).flatMap { try? JSONDecoder().decode(IncompleteSession.self, from: $0) }
        resetWeekIfNeeded()
        adoptWeekMinutes()
        coverMissedDayIfNeeded()
        syncFreezeAward()
        refreshStreakRow()
    }

    /// The week's row (Sunday first), read from the day log so it always agrees with the streak count and the calendar.
    private func refreshStreakRow() {
        let calendar = Calendar(identifier: .gregorian)
        guard let start = calendar.dateInterval(of: .weekOfYear, for: Date())?.start else { return }
        weeklyStreaks = (0..<7).map { calendar.date(byAdding: .day, value: $0, to: start).map(holdsStreak) ?? false }
        UserDefaults.standard.set(weeklyStreaks, forKey: k(Key.streaks))
    }

    // MARK: - The unfinished session

    /// A session is under way: a timer began, or an explanation still has work to do.
    public func leaveSessionOpen(topic: String, chapter: String, subject: String, focusDone: Bool) {
        guard !topic.isEmpty else { return }
        setIncomplete(IncompleteSession(topic: topic, chapter: chapter, subject: subject, focusDone: focusDone))
    }

    /// Nothing is left to continue.
    private func setIncomplete(_ session: IncompleteSession?) {
        incompleteSession = session
        if let session, let data = try? JSONEncoder().encode(session) { UserDefaults.standard.set(data, forKey: k(Key.incomplete)) }
        else { UserDefaults.standard.removeObject(forKey: k(Key.incomplete)) }
    }

    /// At least one session has been finished (explained up to its summary).
    public var hasFinishedSession: Bool { dayLog.values.contains { !$0.explained.isEmpty } }

    /// Finished topics, newest first, each once.
    public func finishedSessions(limit: Int = 5) -> [StudySession] {
        let explained = Set(dayLog.values.flatMap(\.explained))
        var seen = Set<String>()
        return sessions.filter { explained.contains($0.topic) && seen.insert($0.topic).inserted }.prefix(limit).map { $0 }
    }

    // MARK: - Day log and freezes

    private func addTopic(_ topic: String, explained: Bool, on date: Date) {
        guard !topic.isEmpty else { return }
        let key = Self.dayKey(date)
        var record = dayLog[key] ?? DayRecord()
        if !record.topics.contains(topic) { record.topics.append(topic) }
        if explained, !record.explained.contains(topic) { record.explained.append(topic) }
        dayLog[key] = record
    }

    private func saveDayLog() {
        // A year and a bit is kept; older days are dropped
        if let cutoff = Calendar.current.date(byAdding: .day, value: -400, to: Date()) {
            let limit = Self.dayKey(cutoff)
            dayLog = dayLog.filter { $0.key >= limit }
            frozenDays = frozenDays.filter { $0 >= limit }
        }
        let defaults = UserDefaults.standard
        if let data = try? JSONEncoder().encode(dayLog) { defaults.set(data, forKey: k(Key.dayLog)) }
        defaults.set(Array(frozenDays), forKey: k(Key.frozen))
        defaults.set(freezesAvailable, forKey: k(Key.freezes))
        defaults.set(freezeMilestone, forKey: k(Key.milestone))
    }

    /// Every 7 days in a row earns a freeze (two can be kept); a broken streak starts counting again.
    private func syncFreezeAward() {
        let weeks = streakDays / 7
        if weeks > freezeMilestone { freezesAvailable = min(Self.maxFreezes, freezesAvailable + (weeks - freezeMilestone)) }
        freezeMilestone = weeks
        saveDayLog()
    }

    /// Yesterday was missed but the day before had the streak going: a freeze, if one is in hand, covers it.
    private func coverMissedDayIfNeeded() {
        guard freezesAvailable > 0 else { return }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
              let before = calendar.date(byAdding: .day, value: -2, to: today) else { return }
        func held(_ d: Date) -> Bool { holdsStreak(d) || frozenDays.contains(Self.dayKey(d)) }
        guard !held(today), !held(yesterday), held(before) else { return }
        frozenDays.insert(Self.dayKey(yesterday))
        freezesAvailable -= 1
    }

    /// Another learner on the same iPad: their coins, streaks, study minutes and sessions replace the current ones.
    public func switchProfile(namespace: String) {
        guard namespace != self.namespace else { return }
        self.namespace = namespace
        awardedKeys.removeAll()
        load()
    }

    /// Call when the app comes back to the front: a new week (or a profile change) starts the row empty.
    public func refreshWeek() { resetWeekIfNeeded(); coverMissedDayIfNeeded(); syncFreezeAward(); refreshStreakRow() }

    /// The streak row and study chart show the current week (Sunday first); a new week starts empty.
    private func resetWeekIfNeeded() {
        let defaults = UserDefaults.standard
        let calendar = Calendar(identifier: .gregorian)
        guard let weekStart = calendar.dateInterval(of: .weekOfYear, for: Date())?.start else { return }
        let saved = defaults.object(forKey: k(Key.weekStart)) as? Date
        if saved != weekStart {
            weeklyStreaks = Array(repeating: false, count: 7)
            dailyStudyMinutes = Array(repeating: 0, count: 7)
            defaults.set(weekStart, forKey: k(Key.weekStart))
            defaults.set(weeklyStreaks, forKey: k(Key.streaks))
            defaults.set(dailyStudyMinutes, forKey: k(Key.minutes))
        }
    }

    // MARK: - Focus lap

    /// Call when a lap begins: its checkpoints can be awarded once each.
    public func startNewLap() {
        currentLapId = UUID().uuidString
        awardedKeys.removeAll()
    }

    /// Awards one coin for a lap checkpoint ("HALF" or "DONE"), once per lap.
    @discardableResult
    public func awardLapCoin(_ checkpoint: String) -> Bool {
        let key = "\(currentLapId)_\(checkpoint)"
        guard awardedKeys.insert(key).inserted else { return false }
        coins += 1
        UserDefaults.standard.set(coins, forKey: k(Key.coins))
        return true
    }

    /// Pays for something with coins. Returns false, and changes nothing, when there are too few.
    @discardableResult
    public func spend(_ amount: Int) -> Bool {
        guard amount > 0, coins >= amount else { return false }
        coins -= amount
        UserDefaults.standard.set(coins, forKey: k(Key.coins))
        return true
    }

    // MARK: - Session done

    /// A focus session is done: its minutes join today's bar, and filling the daily goal makes today a streak day.
    public func recordSession(studiedSeconds: Int, topic: String = "", chapter: String = "", subject: String = "") {
        resetWeekIfNeeded()
        let calendar = Calendar.current
        let dayIndex = max(0, min(6, calendar.component(.weekday, from: Date()) - 1))
        dailyStudyMinutes[dayIndex] += Double(max(0, studiedSeconds)) / 60.0
        logToday(addingMinutes: Double(max(0, studiedSeconds)) / 60.0)

        if !topic.isEmpty {
            sessions.insert(StudySession(topic: topic, chapter: chapter, subject: subject, date: Date(), seconds: studiedSeconds), at: 0)
            sessions = Array(sessions.prefix(60))
            addTopic(topic, explained: false, on: Date())
        }

        let defaults = UserDefaults.standard
        defaults.set(dailyStudyMinutes, forKey: k(Key.minutes))
        saveSessions()
        syncFreezeAward()
        refreshStreakRow()
    }

    /// A timer run without a topic has its topic chosen afterwards: the session gets its record then. Its minutes were
    /// counted when the timer ended, so they are not added again.
    public func attachTimerSession(seconds: Int, topic: String, chapter: String, subject: String) {
        guard !topic.isEmpty, seconds > 0 else { return }
        resetWeekIfNeeded()
        sessions.insert(StudySession(topic: topic, chapter: chapter, subject: subject, date: Date(), seconds: seconds), at: 0)
        sessions = Array(sessions.prefix(60))
        addTopic(topic, explained: false, on: Date())
        saveSessions()
        syncFreezeAward()
        refreshStreakRow()
    }

    /// An explanation is done: its time joins today's bar, toward the daily goal.
    /// The topic's session of today (from the focus lap) takes the time too; without a lap it gets a record.
    public func recordExplanation(seconds: Int, topic: String, chapter: String, subject: String) {
        resetWeekIfNeeded()
        let calendar = Calendar.current
        let dayIndex = max(0, min(6, calendar.component(.weekday, from: Date()) - 1))
        dailyStudyMinutes[dayIndex] += Double(max(0, seconds)) / 60.0
        logToday(addingMinutes: Double(max(0, seconds)) / 60.0)
        if let index = sessions.firstIndex(where: { $0.topic == topic && calendar.isDate($0.date, inSameDayAs: Date()) }) {
            sessions[index].seconds += max(0, seconds)
        } else {
            // Without a focus lap the record is made here, after the grade, so the note kept from the grade goes in now
            sessions.insert(StudySession(topic: topic, chapter: chapter, subject: subject, date: Date(), seconds: seconds,
                                         reviewNote: pendingReviewNotes[topic]), at: 0)
            sessions = Array(sessions.prefix(60))
        }
        addTopic(topic, explained: true, on: Date())
        if incompleteSession?.topic == topic { setIncomplete(nil) }
        let defaults = UserDefaults.standard
        defaults.set(dailyStudyMinutes, forKey: k(Key.minutes))
        saveSessions()
        syncFreezeAward()
        refreshStreakRow()
    }

    /// The topics studied in the last `days` days, newest first, each once.
    public func recentTopics(days: Int = 5, limit: Int = 5) -> [StudySession] {
        let calendar = Calendar.current
        guard let from = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: Date())) else { return [] }
        var seen = Set<String>()
        return sessions.filter { $0.date >= from && seen.insert($0.topic).inserted }.prefix(limit).map { $0 }
    }

    // MARK: - History for About You

    private func saveSessions() {
        if let data = try? JSONEncoder().encode(sessions) { UserDefaults.standard.set(data, forKey: k(Key.sessions)) }
    }

    /// The last grade's note for each topic, for a session record that does not exist yet
    private var pendingReviewNotes: [String: String] = [:]

    /// After the explanation: remember what to revisit for today's session on the topic (nil when it went well).
    public func noteExplanationResult(topic: String, reviewNote: String?) {
        pendingReviewNotes[topic] = reviewNote
        guard let index = sessions.firstIndex(where: { $0.topic == topic && Calendar.current.isDateInToday($0.date) }) else { return }
        sessions[index].reviewNote = reviewNote
        saveSessions()
    }

    public var studiedMinutesToday: Double {
        dailyStudyMinutes[max(0, min(6, Calendar.current.component(.weekday, from: Date()) - 1))]
    }

    public var sessionsThisWeek: Int {
        guard let start = Calendar(identifier: .gregorian).dateInterval(of: .weekOfYear, for: Date())?.start else { return 0 }
        return sessions.filter { $0.date >= start }.count
    }

    /// Topics whose latest session still has something to work on, newest first.
    public func weakTopics() -> [StudySession] {
        var seen = Set<String>()
        // Every topic is noted as seen before its note is looked at: only the latest session of a topic decides
        return sessions.filter { seen.insert($0.topic).inserted && $0.reviewNote != nil }
    }

    /// How many topics still have something to work on.
    public var topicsToRevisit: Int { weakTopics().count }

    /// Clears the activity history (streaks, study minutes, sessions). Coins stay.
    public func clearStudyData() {
        // TODO (pre-App Store): this clears this device only. Before iCloud is enabled, also delete or overwrite the copy that
        // CloudBackup keeps, or ProgressSnapshot.merged can bring the history back.
        weeklyStreaks = Array(repeating: false, count: 7)
        dailyStudyMinutes = Array(repeating: 0, count: 7)
        sessions = []
        dayLog = [:]
        setIncomplete(nil)
        frozenDays = []
        freezesAvailable = 0
        freezeMilestone = 0
        saveDayLog()
        let defaults = UserDefaults.standard
        defaults.set(weeklyStreaks, forKey: k(Key.streaks))
        defaults.set(dailyStudyMinutes, forKey: k(Key.minutes))
        saveSessions()
    }
}

// MARK: - iCloud backup access

extension StudyProgressManager {
    /// One learner's coins, streak freezes and study days exactly as saved in the settings, for the iCloud backup.
    struct StoredState {
        var coins: Int?
        var freezesAvailable = 0
        var frozenDays: [String] = []
        var freezeMilestone = 0
        var dayLog: [String: DayRecord] = [:]
    }

    private static func storedKey(_ base: String, _ namespace: String) -> String { namespace.isEmpty ? base : base + "_" + namespace }

    static func storedState(namespace: String) -> StoredState {
        let defaults = UserDefaults.standard
        func key(_ base: String) -> String { storedKey(base, namespace) }
        return StoredState(
            coins: defaults.object(forKey: key(Key.coins)) as? Int,
            freezesAvailable: defaults.integer(forKey: key(Key.freezes)),
            frozenDays: defaults.stringArray(forKey: key(Key.frozen)) ?? [],
            freezeMilestone: defaults.integer(forKey: key(Key.milestone)),
            dayLog: defaults.data(forKey: key(Key.dayLog)).flatMap { try? JSONDecoder().decode([String: DayRecord].self, from: $0) } ?? [:])
    }

    static func writeStoredState(_ state: StoredState, namespace: String) {
        let defaults = UserDefaults.standard
        func key(_ base: String) -> String { storedKey(base, namespace) }
        if let coins = state.coins { defaults.set(coins, forKey: key(Key.coins)) }
        defaults.set(state.freezesAvailable, forKey: key(Key.freezes))
        defaults.set(state.frozenDays, forKey: key(Key.frozen))
        defaults.set(state.freezeMilestone, forKey: key(Key.milestone))
        if let data = try? JSONEncoder().encode(state.dayLog) { defaults.set(data, forKey: key(Key.dayLog)) }
    }

    /// Reads the saved values again after a restore wrote them.
    func reloadFromStorage() { awardedKeys.removeAll(); load() }
}
