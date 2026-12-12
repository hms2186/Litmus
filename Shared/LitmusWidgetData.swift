//
//  LitmusWidgetData.swift
//  What the app hands to its widgets: a few flashcards to revise, the week's streak and today's daily goal. The app writes
//  it into an App Group the widgets can read; this file is part of both targets.
//
//  The App Group (`group.dev.Mohith.Litmus`) must be in the entitlements of BOTH the app and the widget extension. Without
//  it the two processes each get their own private defaults and the widgets never see anything the app saves.
//

import Foundation

enum LitmusShared {
    static let appGroup = "group.dev.Mohith.Litmus"
    /// Opens the flashcard deck of a chapter: litmus://deck?chapter=...&subject=...
    static func deckURL(chapter: String, subject: String) -> URL {
        var parts = URLComponents()
        parts.scheme = "litmus"
        parts.host = "deck"
        parts.queryItems = [URLQueryItem(name: "chapter", value: chapter), URLQueryItem(name: "subject", value: subject)]
        return parts.url ?? URL(string: "litmus://deck")!
    }

    /// Opens the Revise tab with no chapter picked: litmus://revise
    static let reviseURL = URL(string: "litmus://revise")!

    /// Opens the Timer, where a session toward the daily goal starts: litmus://timer
    static let timerURL = URL(string: "litmus://timer")!

    static func deckRequest(from url: URL) -> (chapter: String, subject: String)? {
        guard url.scheme == "litmus", url.host == "deck",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let chapter = items.first(where: { $0.name == "chapter" })?.value else { return nil }
        return (chapter, items.first(where: { $0.name == "subject" })?.value ?? "Science")
    }

    /// "yyyy-MM-dd" in the current calendar: the same day key the app's study log uses
    static func dayKey(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

/// A topic the widget offers to revise: its cover (the chapter's textbook diagram) and where tapping it goes.
struct LitmusRevisionTopic: Codable, Hashable, Identifiable {
    var id: String
    var topic: String
    var chapter: String
    var subject: String
    /// File name of the cover in the App Group's covers folder, when the chapter has a diagram
    var cover: String?
    var cardCount: Int
}

struct LitmusWidgetSnapshot: Codable {
    var topics: [LitmusRevisionTopic] = []
    /// Sunday first, as in the app
    var weeklyStreaks: [Bool] = Array(repeating: false, count: 7)
    var streakDays = 0
    /// The last day the streak holds (today when today's goal is filled, otherwise yesterday), as a day key. It lets a widget
    /// that is not redrawn for a while still show 0 once a day has been missed.
    var streakEnds: String?
    var coins = 0
    /// The daily goal in minutes, and the minutes studied on `goalDay`
    var goalMinutes = 120
    var studiedMinutes = 0.0
    var goalDay = ""
    var updated = Date()

    static let empty = LitmusWidgetSnapshot()

    init(topics: [LitmusRevisionTopic] = [], weeklyStreaks: [Bool] = Array(repeating: false, count: 7), streakDays: Int = 0,
         streakEnds: String? = nil, coins: Int = 0, goalMinutes: Int = 120, studiedMinutes: Double = 0, goalDay: String = "", updated: Date = Date()) {
        self.topics = topics
        self.weeklyStreaks = weeklyStreaks
        self.streakDays = streakDays
        self.streakEnds = streakEnds
        self.coins = coins
        self.goalMinutes = goalMinutes
        self.studiedMinutes = studiedMinutes
        self.goalDay = goalDay
        self.updated = updated
    }

    /// A snapshot saved by an earlier version has no goal fields: they read as their defaults instead of failing the whole read
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        topics = try c.decodeIfPresent([LitmusRevisionTopic].self, forKey: .topics) ?? []
        weeklyStreaks = try c.decodeIfPresent([Bool].self, forKey: .weeklyStreaks) ?? Array(repeating: false, count: 7)
        streakDays = try c.decodeIfPresent(Int.self, forKey: .streakDays) ?? 0
        streakEnds = try c.decodeIfPresent(String.self, forKey: .streakEnds)
        coins = try c.decodeIfPresent(Int.self, forKey: .coins) ?? 0
        goalMinutes = try c.decodeIfPresent(Int.self, forKey: .goalMinutes) ?? 120
        studiedMinutes = try c.decodeIfPresent(Double.self, forKey: .studiedMinutes) ?? 0
        goalDay = try c.decodeIfPresent(String.self, forKey: .goalDay) ?? ""
        updated = try c.decodeIfPresent(Date.self, forKey: .updated) ?? Date()
    }

    /// Minutes studied on `date`: what was saved counts only for the day it was saved for
    func minutesStudied(on date: Date) -> Double { goalDay == LitmusShared.dayKey(date) ? studiedMinutes : 0 }

    /// The streak as it stands on `date`: it lapses on its own once a whole day has passed without the goal filled
    func streak(on date: Date) -> Int {
        guard streakDays > 0 else { return 0 }
        // A snapshot from an earlier version does not say where the streak ends: it is taken as it was written
        guard let ends = streakEnds else { return streakDays }
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: date) ?? date
        return ends >= LitmusShared.dayKey(yesterday) ? streakDays : 0
    }
}

enum LitmusWidgetStore {
    private static let key = "litmus_widget_snapshot_v1"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: LitmusShared.appGroup) }

    /// Where the covers are kept, so the widget can draw them (it cannot reach the app's own images)
    static var coversFolder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: LitmusShared.appGroup)?.appendingPathComponent("Covers", isDirectory: true)
    }

    static func coverURL(_ name: String) -> URL? { coversFolder?.appendingPathComponent(name) }

    static func save(_ snapshot: LitmusWidgetSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults?.set(data, forKey: key)
    }

    static func load() -> LitmusWidgetSnapshot {
        guard let data = defaults?.data(forKey: key), let snapshot = try? JSONDecoder().decode(LitmusWidgetSnapshot.self, from: data) else { return .empty }
        return snapshot
    }
}
