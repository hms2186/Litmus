//
//  LitmusHomeWidgets.swift
//  The Home Screen widgets.
//
//  - Revise: a flashcard from what was studied lately, a new one every half hour; tapping it opens the flashcards in the app.
//  - Streak: the week at a glance, with the streak and the coins.
//  - Daily Goal: a ring of today's minutes against the daily goal, on the Home Screen and the Lock Screen.
//  All draw on carbon and red, like the app, with Liquid Glass chips; the app writes what they show into an App Group.
//

import WidgetKit
import SwiftUI

private enum Palette {
    static let red = Color(red: 255/255, green: 38/255, blue: 48/255)
    static let yellow = Color(red: 255/255, green: 204/255, blue: 20/255)
    static let teal = Color(red: 26/255, green: 188/255, blue: 156/255)
    /// The streak flame's red rising into orange, as in the app
    static let fire = LinearGradient(colors: [Color(red: 232/255, green: 38/255, blue: 44/255), Color(red: 255/255, green: 149/255, blue: 0)],
                                     startPoint: .top, endPoint: .bottom)
    static let ink = Color(red: 12/255, green: 12/255, blue: 14/255)

    static var background: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 40/255, green: 6/255, blue: 10/255), ink], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [red.opacity(0.35), .clear], center: .topTrailing, startRadius: 0, endRadius: 220)
        }
    }
}

// MARK: - Revise

struct ReviseEntry: TimelineEntry {
    let date: Date
    let topic: LitmusRevisionTopic?
    /// Position among the topics, for the page dots under the tile
    var index = 0
    var total = 1
}

struct ReviseProvider: TimelineProvider {
    func placeholder(in context: Context) -> ReviseEntry {
        ReviseEntry(date: .now, topic: LitmusRevisionTopic(id: "p", topic: "Acids, Bases and Salts", chapter: "Acids, Bases and Salts", subject: "Science", cover: nil, cardCount: 4))
    }

    func getSnapshot(in context: Context, completion: @escaping (ReviseEntry) -> Void) {
        // The widget gallery shows a sample, so its preview is never empty or stale
        if context.isPreview { completion(placeholder(in: context)); return }
        completion(entries(from: LitmusWidgetStore.load()).first ?? placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ReviseEntry>) -> Void) {
        completion(Timeline(entries: entries(from: LitmusWidgetStore.load()), policy: .atEnd))
    }

    /// The tile slides to the next topic every couple of minutes, like the Revise tile in the app; the system decides when it really redraws.
    private func entries(from snapshot: LitmusWidgetSnapshot) -> [ReviseEntry] {
        guard !snapshot.topics.isEmpty else { return [ReviseEntry(date: .now, topic: nil)] }
        let count = snapshot.topics.count
        let start = Int(Date.now.timeIntervalSince1970 / 120)
        return (0..<30).map { offset in
            let index = (start + offset) % count
            return ReviseEntry(date: .now.addingTimeInterval(Double(offset) * 120), topic: snapshot.topics[index], index: index, total: count)
        }
    }
}

struct ReviseWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ReviseEntry

    var body: some View {
        Group {
            if let topic = entry.topic { content(topic) } else { empty }
        }
        .widgetURL(entry.topic.map { LitmusShared.deckURL(chapter: $0.chapter, subject: $0.subject) } ?? LitmusShared.reviseURL)
        .containerBackground(for: .widget) { Palette.background }
    }

    /// The Revise tile from the app's Home screen, as one extra-large widget: the chapter's cover picture, page dots and
    /// REVISE on a blur at the bottom. It slides to the next topic on its own as the timeline moves on.
    private func cover(_ topic: LitmusRevisionTopic) -> some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [Color(red: 250/255, green: 232/255, blue: 210/255), Color(red: 214/255, green: 228/255, blue: 252/255)], startPoint: .top, endPoint: .bottom)
            if let name = topic.cover, let url = LitmusWidgetStore.coverURL(name), let image = UIImage(contentsOfFile: url.path) {
                // As on the Home tile: the cover fills the whole widget, edge to edge, anchored at the bottom
                Color.clear.overlay(alignment: .bottom) { Image(uiImage: image).resizable().scaledToFill() }
                    .clipped()
            } else {
                Image(systemName: "rectangle.stack.fill").font(.system(size: 64)).foregroundStyle(Color(red: 0.25, green: 0.4, blue: 0.8).opacity(0.55))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            // As on the Home tile: REVISE on its own blur, low on the cover, with the page dots under it
            VStack(spacing: 12) {
                Text("REVISE")
                    .font(.system(size: 30, weight: .heavy))
                    .tracking(3)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .padding(.horizontal, 18).padding(.vertical, 4)
                    .background(.ultraThinMaterial, in: Capsule())
                if entry.total > 1 {
                    // Drawn like the system page dots under the Home tile
                    HStack(spacing: 8) {
                        ForEach(0..<min(entry.total, 5), id: \.self) { dot in
                            Circle().fill(dot == entry.index % 5 ? Color.white : Color.white.opacity(0.45)).frame(width: 7, height: 7)
                        }
                    }
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .background(.black.opacity(0.3), in: Capsule())
                }
            }
            .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Each topic slides in from the side as the entry changes
        .id(topic.id)
        .transition(.push(from: .trailing))
    }

    @ViewBuilder
    private func content(_ topic: LitmusRevisionTopic) -> some View {
        cover(topic)
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Revise", systemImage: "rectangle.stack.fill")
                .font(.system(size: 12, weight: .heavy))
                .foregroundStyle(Palette.red)
            Text("Study a topic and it will appear here.")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
            Spacer(minLength: 0)
        }
        // The widget's own margins are off (for the full-bleed cover), so the text keeps its distance here
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct LitmusReviseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LitmusReviseV2", provider: ReviseProvider()) { entry in
            ReviseWidgetView(entry: entry)
        }
        .configurationDisplayName("Revise")
        .description("The topics you studied lately. Tap one to open its flashcards.")
        // Large is nearly square like the Home tile, and is the size iPhone offers; Extra Large stays for iPad
        .supportedFamilies([.systemLarge, .systemExtraLarge])
        // The cover runs to the widget's edges, as the tile's does, instead of sitting inside the default margins
        .contentMarginsDisabled()
    }
}

// MARK: - Streak

struct StreakEntry: TimelineEntry {
    let date: Date
    let snapshot: LitmusWidgetSnapshot
}

struct StreakProvider: TimelineProvider {
    func placeholder(in context: Context) -> StreakEntry {
        StreakEntry(date: .now, snapshot: LitmusWidgetSnapshot(weeklyStreaks: [false, true, true, true, false, false, false], streakDays: 3, coins: 18))
    }
    func getSnapshot(in context: Context, completion: @escaping (StreakEntry) -> Void) {
        if context.isPreview { completion(placeholder(in: context)); return }
        completion(StreakEntry(date: .now, snapshot: LitmusWidgetStore.load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<StreakEntry>) -> Void) {
        // A second entry at the start of the next day, so today's circle and the streak move on exactly then
        let snapshot = LitmusWidgetStore.load()
        let midnight = Calendar.current.startOfDay(for: .now).addingTimeInterval(86400)
        completion(Timeline(entries: [StreakEntry(date: .now, snapshot: snapshot), StreakEntry(date: midnight, snapshot: snapshot)], policy: .atEnd))
    }
}

struct StreakWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StreakEntry

    private let days = ["S", "M", "T", "W", "T", "F", "S"]
    private var today: Int { Calendar.current.component(.weekday, from: entry.date) - 1 }

    /// The saved week only counts while it is still that week; after midnight on Sunday the row starts empty
    private var streaks: [Bool] {
        let calendar = Calendar(identifier: .gregorian)
        let sameWeek = calendar.isDate(entry.snapshot.updated, equalTo: entry.date, toGranularity: .weekOfYear)
        return sameWeek ? entry.snapshot.weeklyStreaks : Array(repeating: false, count: 7)
    }

    var body: some View {
        Group {
            if family == .systemSmall { activeDays } else { weeklyStreaks }
        }
        .containerBackground(for: .widget) { Palette.background }
    }

    /// Small: the streak as a flame and a number, "Active Days" (Figma "Active Days")
    private var activeDays: some View {
        VStack(spacing: 4) {
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                Image(systemName: "flame.fill").font(.system(size: 40, weight: .bold)).foregroundStyle(Palette.yellow)
                Text("\(entry.snapshot.streak(on: entry.date))")
                    .font(.system(size: 56, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.yellow)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
            }
            Text("Active Days")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.8)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    /// Medium: "Weekly Streaks", the seven days over their circles, the engineer sitting at the right (Figma "streaks medium")
    private var weeklyStreaks: some View {
        HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Weekly Streaks")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    ForEach(0..<7, id: \.self) { index in
                        let done = streaks.indices.contains(index) && streaks[index]
                        VStack(spacing: 6) {
                            Text(days[index]).font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                            Circle()
                                .fill(done ? AnyShapeStyle(Palette.fire) : AnyShapeStyle(index == today ? Palette.yellow : Color.white.opacity(0.18)))
                                .overlay(Circle().strokeBorder(index == today ? Palette.yellow : .white.opacity(0.25), lineWidth: index == today ? 2.5 : 1))
                                .aspectRatio(1, contentMode: .fit)
                                .overlay {
                                    if done { Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(.white) }
                                }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                Spacer(minLength: 0)
            }
            Image("streak_engineer")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 110)
                // Drawn to the waist: it stands on the widget's bottom edge, through the system's content margin
                .padding(.bottom, -16)
                .accessibilityHidden(true)
        }
    }
}

struct LitmusStreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LitmusWeeklyStreakV2", provider: StreakProvider()) { entry in
            StreakWidgetView(entry: entry)
        }
        .configurationDisplayName("Weekly Streaks")
        .description("The days you studied this week.")
        .supportedFamilies([.systemMedium])
    }
}

struct LitmusActiveDaysWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LitmusActiveDaysV2", provider: StreakProvider()) { entry in
            StreakWidgetView(entry: entry)
        }
        .configurationDisplayName("Active Days")
        .description("How many days in a row you have studied.")
        .supportedFamilies([.systemSmall])
    }
}

// MARK: - Daily Goal

struct GoalEntry: TimelineEntry {
    let date: Date
    let snapshot: LitmusWidgetSnapshot

    var goal: Int { max(1, snapshot.goalMinutes) }
    /// Whole minutes studied on the entry's day (a snapshot from another day counts as none)
    var minutes: Int { Int(snapshot.minutesStudied(on: date).rounded(.down)) }
    var fraction: Double { min(1, Double(minutes) / Double(goal)) }
    var met: Bool { minutes >= goal }
}

struct GoalProvider: TimelineProvider {
    func placeholder(in context: Context) -> GoalEntry {
        GoalEntry(date: .now, snapshot: LitmusWidgetSnapshot(goalMinutes: 120, studiedMinutes: 10, goalDay: LitmusShared.dayKey(.now)))
    }
    func getSnapshot(in context: Context, completion: @escaping (GoalEntry) -> Void) {
        if context.isPreview { completion(placeholder(in: context)); return }
        completion(GoalEntry(date: .now, snapshot: LitmusWidgetStore.load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<GoalEntry>) -> Void) {
        // At midnight the ring starts empty for the new day
        let snapshot = LitmusWidgetStore.load()
        let midnight = Calendar.current.startOfDay(for: .now).addingTimeInterval(86400)
        completion(Timeline(entries: [GoalEntry(date: .now, snapshot: snapshot), GoalEntry(date: midnight, snapshot: snapshot)], policy: .atEnd))
    }
}

/// Concentric rings in light pink and black, the target in the middle of the goal ring.
private struct TargetGlyph: View {
    var body: some View {
        GeometryReader { proxy in
            let d = min(proxy.size.width, proxy.size.height)
            ZStack {
                ForEach(Array([(1.0, true), (0.78, false), (0.58, true), (0.38, false), (0.24, true)].enumerated()), id: \.offset) { _, ring in
                    Circle()
                        .fill(ring.1 ? Color(red: 255/255, green: 224/255, blue: 224/255) : .black)
                        .frame(width: d * ring.0, height: d * ring.0)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}

/// The ring: a dark red track with the progress over it in a pink-to-red sweep, rounded at both ends, from 12 o'clock.
private struct GoalRing: View {
    let fraction: Double
    var line: CGFloat

    private var sweep: AngularGradient {
        AngularGradient(colors: [Color(red: 1, green: 20/255, blue: 110/255), Color(red: 0.9, green: 0, blue: 50/255), Color(red: 217/255, green: 0, blue: 25/255)],
                        center: .center, startAngle: .degrees(0), endAngle: .degrees(360 * max(0.05, fraction)))
    }

    var body: some View {
        ZStack {
            Circle().stroke(Color(red: 0.26, green: 0, blue: 0.03), lineWidth: line)
            if fraction > 0 {
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(sweep, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            // The black disc the target sits on
            Circle().fill(.black).padding(line)
            TargetGlyph().padding(line * 2.1)
        }
    }
}

struct GoalWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GoalEntry

    private var value: Color { Color(red: 214/255, green: 0, blue: 70/255) }
    private var minutesText: String { "\(entry.minutes)/\(entry.goal) MINS" }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular: circular
            case .accessoryRectangular: rectangular
            case .accessoryInline: Text("Daily goal \(entry.minutes)/\(entry.goal) min")
            default: card
            }
        }
        .widgetURL(LitmusShared.timerURL)
        .containerBackground(for: .widget) {
            if family == .systemSmall || family == .systemMedium { Color(red: 20/255, green: 20/255, blue: 20/255) } else { Color.clear }
        }
    }

    /// Home Screen: the ring over "DAILY GOAL" and the minutes, as on the design
    private var card: some View {
        VStack(alignment: .leading, spacing: 6) {
            GoalRing(fraction: entry.fraction, line: 10)
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 0) {
                Text("DAILY GOAL")
                    .font(.system(size: 11, weight: .regular))
                    .tracking(0.6)
                    .foregroundStyle(.white)
                Text(minutesText)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(value)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 4)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Daily goal")
        .accessibilityValue("\(entry.minutes) of \(entry.goal) minutes")
    }

    /// Lock Screen ring, like an Activity ring: the progress around a target
    private var circular: some View {
        Gauge(value: entry.fraction) {
            Text("Goal")
        } currentValueLabel: {
            Image(systemName: entry.met ? "checkmark" : "target").widgetAccentable()
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .accessibilityLabel("Daily goal")
        .accessibilityValue("\(entry.minutes) of \(entry.goal) minutes")
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label("Daily Goal", systemImage: "target").font(.headline).widgetAccentable()
            Text("\(entry.minutes) of \(entry.goal) min").font(.body)
            Gauge(value: entry.fraction) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct LitmusDailyGoalWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LitmusDailyGoalV1", provider: GoalProvider()) { entry in
            GoalWidgetView(entry: entry)
        }
        .configurationDisplayName("Daily Goal")
        .description("Today's study time against your daily goal.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
