//
//  ReminderSchedule.swift
//  When study reminders arrive: every 1 to 4 hours through the day, or once a day.
//

import Foundation

/// How often study reminders come. The raw value is the number of hours between two of them; 0 is once a day.
enum ReminderInterval: Int, CaseIterable, Identifiable {
    case hour = 1, twoHours = 2, threeHours = 3, fourHours = 4, daily = 0

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .hour: "Every Hour"
        case .daily: "Once a Day"
        default: "Every \(rawValue) Hours"
        }
    }

    /// The times of day to remind at, as minutes after midnight: from the start, one interval apart, up to and including
    /// the end. 8 am to 8 pm: none at night, and none together with the streak reminder at 9 pm.
    func times(from start: Int = 8 * 60, until end: Int = 20 * 60) -> [Int] {
        guard self != .daily, end > start else { return [start] }
        return Array(stride(from: start, through: min(end, 24 * 60 - 1), by: rawValue * 60))
    }

    /// What to schedule, given that the system keeps at most 64 waiting requests per app. A time repeats every day. Once today's
    /// goal is met, the times still to come today are skipped: those are set for the next few days one by one, and go back to
    /// repeating the next time the app is used.
    static func plan(times: [Int], now: Int, goalMet: Bool) -> (repeating: [Int], dated: [(time: Int, daysAhead: Int)]) {
        guard goalMet else { return (times, []) }
        let left = times.filter { $0 > now }
        guard !left.isEmpty else { return (times, []) }
        let days = min(3, max(1, 48 / left.count))
        return (times.filter { $0 <= now }, (1...days).flatMap { day in left.map { ($0, day) } })
    }
}
