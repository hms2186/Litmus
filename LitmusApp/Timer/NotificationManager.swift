//
//  NotificationManager.swift
//  Local notifications, kept to four that are useful and sent only when they are needed (HIG: Notifications).
//
//  | Notification          | Interruption level | Sound                    | Out-of-app action                       |
//  | Focus Session Complete| time sensitive     | f1_radio_notification    | +5 Min Break                            |
//  | Time to Study         | active             | system default           | Snooze 30 Min                           |
//  | Streak at Risk        | active             | system default           | Snooze 1 Hour                           |
//  | Concept Ready for Rev.| passive            | none                     | Skip for Now                            |
//
//  Rules kept here:
//  - Titles are in title case without punctuation, bodies are one complete sentence, and the app's name is never in either.
//  - Each kind has fixed request identifiers (study reminders have one per time of day), so scheduling again replaces what is
//    still waiting instead of stacking.
//  - Study reminders come every 1 to 4 hours through the day, or once a day, and stop for the day once the
//    daily goal is met (ReminderSchedule.swift).
//  - Each kind has its own category with a hidden-preview placeholder, so the Lock Screen shows no content when previews
//    are off. Nothing about marks, scores or attempts is ever in a notification.
//  - Actions only do something without opening the app (snooze, a break, skip). Tapping a notification opens the screen
//    it is about (its "url"), which is why there is no "Open" action.
//  - The app icon never shows a badge: it is cleared whenever the app opens.
//  - With the app open nothing is shown as a banner; the screen already says it (the timer goes to the celebration).
//  - Permission is asked for in context: when the first session starts, or when a switch is turned on in Settings.
//  - Errors are shown as alerts in the app, never as notifications.
//

import Foundation
import UserNotifications
import UIKit

/// The switches in Settings. A switch nobody has touched counts as on; the system's own permission still decides
/// whether anything is shown.
enum NotificationPrefs {
    enum Kind: String, CaseIterable {
        case focusTimer = "notif_focus_alerts"
        case dailyReminder = "notif_daily_reminder"
        case streakProtection = "notif_streak_protection"
        case conceptReview = "notif_concept_nudges"
    }

    static func isOn(_ kind: Kind) -> Bool { UserDefaults.standard.object(forKey: kind.rawValue) as? Bool ?? true }
    static func set(_ kind: Kind, _ on: Bool) { UserDefaults.standard.set(on, forKey: kind.rawValue) }

    /// Hours between study reminders (`ReminderInterval`)
    static let intervalKey = "notif_every_hours"
    /// Every 4 hours, the gentlest, unless chosen otherwise. Someone who had already picked their own daily time keeps it.
    static var interval: ReminderInterval {
        get {
            if let hours = UserDefaults.standard.object(forKey: intervalKey) as? Int { return ReminderInterval(rawValue: hours) ?? .fourHours }
            return UserDefaults.standard.object(forKey: dailyTimeKey) == nil ? .fourHours : .daily
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: intervalKey) }
    }
    static func date(minutes: Int) -> Date {
        Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
    }
    static func minutes(of date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    static let dailyTimeKey = "notif_daily_minutes"
    /// The time of the one reminder when they come once a day, as minutes after midnight. Evening by default.
    static var dailyMinutes: Int {
        get { UserDefaults.standard.object(forKey: dailyTimeKey) as? Int ?? 18 * 60 }
        set { UserDefaults.standard.set(min(max(newValue, 0), 24 * 60 - 1), forKey: dailyTimeKey) }
    }
    static var dailyTime: Date {
        get { date(minutes: dailyMinutes) }
        set { dailyMinutes = minutes(of: newValue) }
    }

    /// A concept the student chose to skip for now: it is not suggested again straight away
    static let skippedConceptKey = "notif_concept_skipped"
}

@MainActor
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private let center = UNUserNotificationCenter.current()

    // Fixed identifiers: a new request with the same one replaces the old
    private enum ID {
        static let focus = "litmus.focus.complete"
        static let breakOver = "litmus.break.complete"
        /// The start of every study reminder's identifier; the time of day follows
        static let daily = "litmus.daily.reminder"
        static let dailySnooze = "litmus.daily.snooze"
        static let streak = "litmus.streak.risk"
        static let streakSnooze = "litmus.streak.snooze"
        static let concept = "litmus.concept.review"
    }

    private enum Category {
        static let focus = "litmus.category.focus"
        static let daily = "litmus.category.daily"
        static let streak = "litmus.category.streak"
        static let concept = "litmus.category.concept"
    }

    private enum Action {
        static let breakFive = "litmus.action.break5"
        static let snoozeDaily = "litmus.action.snooze30"
        static let snoozeStreak = "litmus.action.snooze60"
        static let skipConcept = "litmus.action.skip"
    }

    private static let focusSound = UNNotificationSound(named: UNNotificationSoundName("f1_radio_notification.mp3"))

    private override init() {
        super.init()
        center.delegate = self
        registerCategories()
    }

    /// Called as the app launches, so the delegate is in place before a tapped notification is delivered
    static func start() { _ = shared }

    private func registerCategories() {
        func action(_ id: String, _ title: String, _ symbol: String) -> UNNotificationAction {
            // No .foreground option: these never open the app
            UNNotificationAction(identifier: id, title: title, options: [], icon: UNNotificationActionIcon(systemImageName: symbol))
        }
        func category(_ id: String, _ actions: [UNNotificationAction], hidden: String) -> UNNotificationCategory {
            UNNotificationCategory(identifier: id, actions: actions, intentIdentifiers: [], hiddenPreviewsBodyPlaceholder: hidden, options: [])
        }
        center.setNotificationCategories([
            category(Category.focus, [action(Action.breakFive, "+5 Min Break", "cup.and.saucer")], hidden: "Focus timer update"),
            category(Category.daily, [action(Action.snoozeDaily, "Snooze 30 Min", "clock.arrow.circlepath")], hidden: "Study reminder"),
            category(Category.streak, [action(Action.snoozeStreak, "Snooze 1 Hour", "clock")], hidden: "Streak reminder"),
            category(Category.concept, [action(Action.skipConcept, "Skip for Now", "forward.end")], hidden: "Review suggestion"),
        ])
    }

    /// Everything that is waiting or shown goes (Reset App, or the last switch turned off)
    func cancelAll() {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }

    /// The app is in front: what was delivered is old news, and the icon carries no badge
    func appBecameActive() {
        center.removeAllDeliveredNotifications()
        center.setBadgeCount(0) { _ in }
    }

    // MARK: Focus session complete

    /// Schedules "Focus Session Complete" for when the timer ends, so it arrives with the app in the background.
    func scheduleTimerFinished(topic: String, after seconds: TimeInterval, totalMinutes: Int? = nil) async {
        guard NotificationPrefs.isOn(.focusTimer) else { return }
        guard await authorizedOrAsk() else { return }
        let minutes = totalMinutes ?? max(1, Int((seconds / 60).rounded()))
        let content = UNMutableNotificationContent()
        content.title = "Focus Session Complete"
        content.body = topic.trimmingCharacters(in: .whitespaces).isEmpty
            ? "Your \(minutes)-minute session has finished."
            : "Your \(minutes)-minute session for \(topic) has finished."
        content.sound = Self.focusSound
        // Happening right now: the one kind that may break through a Focus
        content.interruptionLevel = .timeSensitive
        content.relevanceScore = 1
        content.categoryIdentifier = Category.focus
        content.threadIdentifier = "litmus.session"
        // With no topic there is nothing to explain yet: the app opens where the session ended
        content.userInfo = ["url": topic.trimmingCharacters(in: .whitespaces).isEmpty ? "litmus://timer" : "litmus://explain"]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false)
        try? await center.add(UNNotificationRequest(identifier: ID.focus, content: content, trigger: trigger))
    }

    /// The session ended with the app open, or was paused or reset: nothing is left to announce
    func cancelTimerFinished() {
        center.removePendingNotificationRequests(withIdentifiers: [ID.focus])
    }

    /// "+5 Min Break": one more notice when the break is over
    private func scheduleBreakOver(opening url: String) async {
        let content = UNMutableNotificationContent()
        content.title = "Break Complete"
        content.body = "Your 5-minute break has finished."
        content.sound = Self.focusSound
        content.interruptionLevel = .timeSensitive
        content.categoryIdentifier = Category.focus
        content.threadIdentifier = "litmus.session"
        content.userInfo = ["url": url]
        try? await center.add(UNNotificationRequest(identifier: ID.breakOver, content: content,
                                                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5 * 60, repeats: false)))
    }

    // MARK: Daily reminder, streak protection and concept review

    /// Brings the three progress-based notifications in line with the switches and with what the student has done. Called as
    /// progress changes and as the app leaves the screen; each kind has one identifier, so this only ever replaces.
    func syncProgressReminders() async {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: break
        default: return
        }
        await syncDaily()
        await syncStreak()
        await syncConcept()
    }

    /// One repeating calendar request for each time of day. What is no longer wanted is taken away first.
    private func syncDaily() async {
        var wanted: [UNNotificationRequest] = []
        if NotificationPrefs.isOn(.dailyReminder) {
            let interval = NotificationPrefs.interval
            let calendar = Calendar.current
            func add(_ minutes: Int, _ suffix: String, repeats: Bool, on day: DateComponents = DateComponents()) {
                var time = day
                time.hour = minutes / 60
                time.minute = minutes % 60
                wanted.append(UNNotificationRequest(identifier: "\(ID.daily).\(minutes)\(suffix)", content: dailyContent(),
                                                    trigger: UNCalendarNotificationTrigger(dateMatching: time, repeats: repeats)))
            }
            if interval == .daily {
                add(NotificationPrefs.dailyMinutes, "", repeats: true)
            } else {
                let plan = ReminderInterval.plan(times: interval.times(),
                                                 now: NotificationPrefs.minutes(of: Date()),
                                                 goalMet: StudyProgressManager.shared.goalMetToday)
                for time in plan.repeating { add(time, "", repeats: true) }
                for item in plan.dated {
                    guard let day = calendar.date(byAdding: .day, value: item.daysAhead, to: Date()) else { continue }
                    add(item.time, ".day\(item.daysAhead)", repeats: false, on: calendar.dateComponents([.year, .month, .day], from: day))
                }
            }
        } else {
            center.removePendingNotificationRequests(withIdentifiers: [ID.dailySnooze])
        }
        let keep = Set(wanted.map(\.identifier))
        let waiting = await center.pendingNotificationRequests().map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: waiting.filter { $0.hasPrefix(ID.daily) && !keep.contains($0) })
        for request in wanted { try? await center.add(request) }
    }

    private func dailyContent() -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "Time to Study"
        content.body = "A short session now counts toward today’s goal."
        content.sound = .default
        content.interruptionLevel = .active
        content.categoryIdentifier = Category.daily
        content.threadIdentifier = "litmus.daily"
        content.userInfo = ["url": "litmus://timer"]
        return content
    }

    /// One reminder, for tonight when today's goal is still open, otherwise for tomorrow night, while there is a streak to keep.
    private func syncStreak() async {
        center.removePendingNotificationRequests(withIdentifiers: [ID.streak, ID.streakSnooze])
        guard NotificationPrefs.isOn(.streakProtection) else { return }
        let progress = StudyProgressManager.shared
        let streak = progress.streakDays
        guard streak > 0 else { return }
        let calendar = Calendar.current
        var day = Date()
        if progress.goalMetToday { day = calendar.date(byAdding: .day, value: 1, to: day) ?? day }
        guard let fire = calendar.date(bySettingHour: 21, minute: 0, second: 0, of: day), fire > Date() else { return }
        let content = UNMutableNotificationContent()
        content.title = "Streak at Risk"
        content.body = "Your \(streak)-day study streak is still open before midnight."
        content.sound = .default
        content.interruptionLevel = .active
        content.categoryIdentifier = Category.streak
        content.threadIdentifier = "litmus.streak"
        content.userInfo = ["url": "litmus://timer"]
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        try? await center.add(UNNotificationRequest(identifier: ID.streak, content: content,
                                                    trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
    }

    /// One quiet suggestion, for a topic whose last explanation left something to work on
    private func syncConcept() async {
        center.removePendingNotificationRequests(withIdentifiers: [ID.concept])
        guard NotificationPrefs.isOn(.conceptReview) else { return }
        let weak = StudyProgressManager.shared.weakTopics()
        let skipped = UserDefaults.standard.string(forKey: NotificationPrefs.skippedConceptKey)
        guard let pick = weak.first(where: { $0.topic != skipped }) ?? weak.first else { return }
        let calendar = Calendar.current
        // The next 4 pm that is at least a few hours away
        var fire = calendar.date(bySettingHour: 16, minute: 0, second: 0, of: Date()) ?? Date()
        if fire < Date().addingTimeInterval(3 * 3600) { fire = calendar.date(byAdding: .day, value: 1, to: fire) ?? fire }
        let content = UNMutableNotificationContent()
        content.title = "Concept Ready for Review"
        content.body = "\(pick.topic) is due for a quick refresh."
        // Seen at leisure: no sound, and the screen stays dark
        content.sound = nil
        content.interruptionLevel = .passive
        content.categoryIdentifier = Category.concept
        content.threadIdentifier = "litmus.concept"
        content.userInfo = ["url": LitmusShared.deckURL(chapter: pick.chapter, subject: pick.subject.isEmpty ? "Science" : pick.subject).absoluteString,
                            "topic": pick.topic]
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        try? await center.add(UNNotificationRequest(identifier: ID.concept, content: content,
                                                    trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
    }

    // MARK: Permission

    /// True when notifications are allowed. Asks once, the first time it is needed, and never again after an answer.
    @discardableResult
    func authorizedOrAsk() async -> Bool {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        // Alerts and sounds only: the icon never carries a badge
        case .notDetermined: return (try? await center.requestAuthorization(options: [.alert, .sound])) == true
        default: return false
        }
    }

    // MARK: UNUserNotificationCenterDelegate

    /// An action runs without opening the app; tapping the notification goes to the screen it is about (the "url" it
    /// carries). The completion handler form is used on purpose: the system must be told "done" on the main thread, and
    /// the async form told it from a background one, which crashed the app when a notification was tapped.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let action = response.actionIdentifier
        let url = info["url"] as? String
        let topic = info["topic"] as? String
        nonisolated(unsafe) let done = completionHandler
        DispatchQueue.main.async {
            Task { @MainActor in
                await NotificationManager.shared.handle(action: action, url: url, topic: topic)
                done()
            }
        }
    }

    private func handle(action: String, url text: String?, topic: String?) async {
        switch action {
        case UNNotificationDefaultActionIdentifier:
            if let text, let url = URL(string: text) { UIApplication.shared.open(url, options: [:], completionHandler: nil) }
        case Action.breakFive:
            await scheduleBreakOver(opening: text ?? "litmus://explain")
        case Action.snoozeDaily:
            try? await center.add(UNNotificationRequest(identifier: ID.dailySnooze, content: dailyContent(),
                                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: 30 * 60, repeats: false)))
        case Action.snoozeStreak:
            // Still before midnight: a streak is only at risk until the day ends
            let content = UNMutableNotificationContent()
            let streak = StudyProgressManager.shared.streakDays
            content.title = "Streak at Risk"
            content.body = "Your \(max(1, streak))-day study streak is still open before midnight."
            content.sound = .default
            content.interruptionLevel = .active
            content.categoryIdentifier = Category.streak
            content.threadIdentifier = "litmus.streak"
            content.userInfo = ["url": "litmus://timer"]
            let calendar = Calendar.current
            let later = Date().addingTimeInterval(3600)
            if calendar.isDate(later, inSameDayAs: Date()), !StudyProgressManager.shared.goalMetToday {
                try? await center.add(UNNotificationRequest(identifier: ID.streakSnooze, content: content,
                                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false)))
            }
        case Action.skipConcept:
            if let topic { UserDefaults.standard.set(topic, forKey: NotificationPrefs.skippedConceptKey) }
            await syncConcept()
        default:
            break
        }
    }

    /// With the app open there is nothing to announce: the screen already shows it.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([])
    }
}
