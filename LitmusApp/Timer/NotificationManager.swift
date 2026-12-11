//
//  NotificationManager.swift
//  Notifications, kept to the few that are useful, and sent only when they are needed (HIG: Notifications).
//
//  - Timer finished: scheduled when a session starts, so it arrives with the app in the background. It is cancelled
//    when the session ends with the app open, and never shown as a banner over the app itself.
//  - Revisit: one reminder, a day after an explanation that left a gap, and only if Study Reminders is on in Settings.
//  - Revise reminders: with Study Reminders on, a few gentle nudges at growing intervals (1, 3 and 7 days), each naming one
//    topic that was studied lately; tapping one opens that topic's flashcards. Opening the app clears them.
//  - Study Reminders (Settings): a daily reminder at 5 pm, addressed to the student and naming their last topic, and
//    a "streak at risk" nudge at 8 pm on days with no study. See StudyReminder and refreshPersonalReminders.
//  - Through the day (same switch): one short, useful message every hour or two, between 9 am and 9 pm, at varied
//    intervals, each about the student's own topic, flashcards, streak or daily goal, or one study tip. They are cleared
//    whenever the app opens and written again as it leaves, so they always match what the student last did.
//
//  Wording follows the HIG (Notifications): a short title that says what it is about, a body that adds one useful
//  fact, sentence case, no app name, and no "open the app" instructions. Tapping one goes to the screen it is about.
//  Permission is asked for in context: when the first session starts, not when the app opens or during the tour.
//

import Foundation
import UserNotifications
import UIKit

@MainActor
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private let center = UNUserNotificationCenter.current()
    private let timerID = "litmus_timer_finished"

    private override init() {
        super.init()
        center.delegate = self
    }

    /// The Notifications switch in Settings. Every notification the app sends checks it first.
    /// Not yet chosen counts as on: the system's own permission is still what decides whether anything is shown.
    static var isEnabled: Bool { UserDefaults.standard.object(forKey: "settings_study_reminders") as? Bool ?? true }

    /// The switch was turned off: nothing already scheduled may still arrive, and nothing shown stays in the list.
    func cancelAll() {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }

    // MARK: Timer finished

    /// Schedules "Timer finished" for when the session ends. The first time, this is where permission is asked for.
    func scheduleTimerFinished(topic: String, after seconds: TimeInterval, totalMinutes: Int? = nil) async {
        guard Self.isEnabled else { return }
        guard await authorizedOrAsk() else { return }
        let content = UNMutableNotificationContent()
        let minutes = totalMinutes ?? max(1, Int((seconds / 60).rounded()))
        content.title = topic.isEmpty ? "Focus session complete" : "\(topic): focus complete"
        content.body = "You focused for \(minutes) min. Explain it now, while it is fresh, to earn your coins."
        content.threadIdentifier = "litmus.session"
        content.sound = .default
        content.userInfo = ["url": "litmus://explain"]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false)
        try? await center.add(UNNotificationRequest(identifier: timerID, content: content, trigger: trigger))

        // A second, quieter nudge 15 minutes later if the app was never opened: explaining soon is what makes it stick
        let nudge = UNMutableNotificationContent()
        nudge.title = topic.isEmpty ? "Explain what you just studied" : "Explain \(topic)"
        nudge.body = "One minute in your own words helps it stick."
        nudge.threadIdentifier = "litmus.session"
        nudge.sound = .default
        nudge.userInfo = ["url": "litmus://explain"]
        let later = UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds) + 15 * 60, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: explainNudgeID, content: nudge, trigger: later))
    }

    private var explainNudgeID: String { "litmus_explain_nudge" }

    func cancelTimerFinished() {
        center.removePendingNotificationRequests(withIdentifiers: [timerID, explainNudgeID])
    }

    // MARK: Revisit

    /// One reminder a day after an explanation that missed something, for people who turned Study Reminders on.
    func scheduleRevisit(topic: String) async {
        guard UserDefaults.standard.bool(forKey: "settings_study_reminders") else { return }
        guard await authorizedOrAsk() else { return }
        let content = UNMutableNotificationContent()
        content.title = "Revisit \(topic)"
        content.body = "Yesterday's explanation missed a point. Try it again in about a minute."
        content.threadIdentifier = "litmus.revisit"
        content.sound = .default
        content.userInfo = ["url": "litmus://explain"]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 24 * 60 * 60, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: "litmus_revisit_\(topic)", content: content, trigger: trigger))
    }

    func cancelRevisit(topic: String) {
        center.removePendingNotificationRequests(withIdentifiers: ["litmus_revisit_\(topic)"])
    }

    // MARK: Revise reminders

    private let reviseIDs = (1...3).map { "litmus_revise_\($0)" }

    /// Sets up the nudges for the topics studied lately; each interval names a different topic when there are several.
    func scheduleReviseReminders(topics: [LitmusRevisionTopic]) async {
        cancelReviseReminders()
        guard UserDefaults.standard.bool(forKey: "settings_study_reminders"), !topics.isEmpty else { return }
        guard await authorizedOrAsk() else { return }
        for (index, days) in [1, 3, 7].enumerated() {
            let topic = topics[index % topics.count]
            let content = UNMutableNotificationContent()
            content.title = "Revise \(topic.topic)"
            let streak = StudyProgressManager.shared.streakDays
            let lead = days == 1 ? "Yesterday's topic." : (days == 3 ? "Memories start to fade after about three days." : "A week on is a good time to test yourself.")
            let cards = topic.cardCount == 1 ? "1 flashcard is ready." : "\(topic.cardCount) flashcards are ready."
            content.body = "\(lead) \(cards)" + (streak > 1 ? " Keep your \(streak)-day streak going." : "")
            content.threadIdentifier = "litmus.revise"
            content.sound = .default
            content.userInfo = ["url": LitmusShared.deckURL(chapter: topic.chapter, subject: topic.subject).absoluteString]
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: Double(days) * 24 * 60 * 60, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: reviseIDs[index], content: content, trigger: trigger))
        }
    }

    func cancelReviseReminders() {
        center.removePendingNotificationRequests(withIdentifiers: reviseIDs)
    }

    // MARK: Personal reminders

    private let streakIDs = (0...2).map { "litmus_streak_risk_\($0)" }

    /// Called as the app leaves the screen: rewrites the daily reminder with the student's name and last topic, and lines
    /// up "streak at risk" evening nudges (8 pm) for today, if today's goal is not filled yet, and the next two days.
    /// Studying cancels today's (see `clearStreakRisk`). Only with Study Reminders on, and only once permission was given.
    func refreshPersonalReminders(name: String, topic: String?) async {
        guard UserDefaults.standard.bool(forKey: "settings_study_reminders") else { return }
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: break
        default: return
        }
        _ = await StudyReminder.schedule(name: name, topic: topic)
        await scheduleEngagement(name: name, topics: LitmusWidgetStore.load().topics)

        center.removePendingNotificationRequests(withIdentifiers: streakIDs)
        let progress = StudyProgressManager.shared
        let streak = progress.streakDays
        let first = name.trimmingCharacters(in: .whitespaces)
        let calendar = Calendar.current
        for offset in 0...2 {
            if offset == 0 && progress.goalMetToday { continue }
            guard let day = calendar.date(byAdding: .day, value: offset, to: Date()),
                  let fire = calendar.date(bySettingHour: 20, minute: 0, second: 0, of: day), fire > Date() else { continue }
            let content = UNMutableNotificationContent()
            let atStake = streak
            if atStake >= 2 {
                content.title = "Your \(atStake)-day streak is at risk"
                content.body = first.isEmpty ? "Fill today's daily goal to keep it going." : "\(first), fill today's daily goal to keep it going."
            } else {
                content.title = "Today's goal is not filled yet"
                content.body = first.isEmpty ? "Fill your daily goal to start a streak." : "\(first), fill your daily goal to start a streak."
            }
            content.threadIdentifier = "litmus.streak"
            content.sound = .default
            content.userInfo = ["url": "litmus://timer"]
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: streakIDs[offset], content: content, trigger: trigger))
        }
    }

    /// The app is open or something was studied: tonight's nudge is not needed.
    func clearStreakRisk() {
        center.removePendingNotificationRequests(withIdentifiers: streakIDs)
        center.removePendingNotificationRequests(withIdentifiers: engagementIDs)
    }

    // MARK: Through the day

    private let engagementCount = 14
    private var engagementIDs: [String] { (0..<engagementCount).map { "litmus_engage_\($0)" } }

    /// Short study tips, for the messages that are not about the student's own work.
    private static let studyTips: [(title: String, body: String)] = [
        ("Test yourself first", "Trying to recall before you re-read builds memory faster than reading again."),
        ("Short sessions work", "Twenty-five focused minutes with a break beat one long stretch."),
        ("Explain it out loud", "Gaps show up quickly when you explain a topic in your own words."),
        ("Review before sleep", "Looking over one topic tonight helps it settle in memory."),
        ("Mix your topics", "Switching between topics feels harder and helps you remember more."),
        ("Space it out", "Coming back to a topic after a day or two makes it last."),
    ]

    /// Lines up a message every hour or two, at varied intervals, between 9 am and 9 pm, for about the next day and a
    /// half. Each is about the student's own topic, flashcards, streak or daily goal, or a study tip, and opens the screen
    /// it is about. Written as the app leaves the screen and cleared when it opens (see `clearStreakRisk`).
    func scheduleEngagement(name: String, topics: [LitmusRevisionTopic]) async {
        center.removePendingNotificationRequests(withIdentifiers: engagementIDs)
        let calendar = Calendar.current
        let progress = StudyProgressManager.shared
        let streak = progress.streakDays
        let today = progress.goalProgress(on: Date())
        let first = name.trimmingCharacters(in: .whitespaces)

        // Candidate messages, in a mixed order that repeats only after the whole set has been used
        var pool: [(title: String, body: String, url: String)] = []
        for topic in topics.prefix(3) {
            pool.append(("Explain \(topic.topic)", "Say it from memory, in your own words. It takes about a minute.", "litmus://explain"))
            if topic.cardCount > 0 {
                let cards = topic.cardCount == 1 ? "1 flashcard" : "\(topic.cardCount) flashcards"
                pool.append(("\(cards) on \(topic.topic)", "A few minutes of recall now makes it easier to remember later.",
                             LitmusShared.deckURL(chapter: topic.chapter, subject: topic.subject).absoluteString))
            }
        }
        if !today.met {
            let left = max(1, Int(Double(today.goal) - today.minutes.rounded()))
            let leftText = left >= 60 ? "\(left / 60) h" + (left % 60 > 0 ? " \(left % 60) min" : "") : "\(left) min"
            pool.append(("\(leftText) left in your daily goal", first.isEmpty ? "One focus session gets you closer." : "\(first), one focus session gets you closer.", "litmus://timer"))
            if streak > 0 {
                pool.append(("Keep your \(streak)-day streak", "Fill today's goal and it grows to \(streak + 1) days.", "litmus://timer"))
            } else {
                pool.append(("Start a streak today", "Fill your daily goal to light today's flame.", "litmus://timer"))
            }
        }
        for tip in Self.studyTips { pool.append((tip.title, tip.body, "litmus://timer")) }
        pool.shuffle()
        guard !pool.isEmpty else { return }

        // Times: the first one 70 to 130 minutes from now, each next one 70 to 130 minutes after, kept to 9 am to 9 pm
        // Not during a session: while a timer is running, the first message comes well after it ends
        var start = Date()
        for request in await center.pendingNotificationRequests() where request.identifier == timerID {
            if let fire = (request.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate() { start = max(start, fire.addingTimeInterval(30 * 60)) }
        }
        var when = start.addingTimeInterval(Double.random(in: 70...130) * 60)
        let horizon = start.addingTimeInterval(36 * 3600)
        var index = 0
        while index < engagementCount, when < horizon {
            let hour = calendar.component(.hour, from: when)
            if hour < 9 || hour >= 21 {
                // Outside waking hours: move to the next 9 am, a little after it
                let nextDay = hour >= 21 ? calendar.date(byAdding: .day, value: 1, to: when) ?? when : when
                when = (calendar.date(bySettingHour: 9, minute: Int.random(in: 0...25), second: 0, of: nextDay) ?? when)
                continue
            }
            let message = pool[index % pool.count]
            let content = UNMutableNotificationContent()
            content.title = message.title
            content.body = message.body
            content.threadIdentifier = "litmus.today"
            content.sound = .default
            content.userInfo = ["url": message.url]
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: when)
            try? await center.add(UNNotificationRequest(identifier: "litmus_engage_\(index)", content: content,
                                                        trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
            index += 1
            when = when.addingTimeInterval(Double.random(in: 70...130) * 60)
        }
    }

    // MARK: Permission

    /// True when notifications are allowed. Asks once, the first time it is needed, and never again after an answer.
    private func authorizedOrAsk() async -> Bool {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .notDetermined:
            // The tour's timer is not saved, so it is not the moment to ask: the first real session asks instead
            if CoachTourState.shared.isShowing { return false }
            return (try? await center.requestAuthorization(options: [.alert, .sound])) == true
        default: return false
        }
    }

    // MARK: UNUserNotificationCenterDelegate

    /// Tapping a notification goes to the screen it is about (the "url" it carries). The completion handler form is
    /// used on purpose: the system must be told "done" on the main thread, and the async form told it from a background
    /// one, which crashed the app when a notification was tapped.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let text = response.notification.request.content.userInfo["url"] as? String
        nonisolated(unsafe) let done = completionHandler
        DispatchQueue.main.async {
            if let text, let url = URL(string: text) { UIApplication.shared.open(url) }
            done()
        }
    }

    /// With the app open there is nothing to announce: the screen already shows it.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([])
    }
}
