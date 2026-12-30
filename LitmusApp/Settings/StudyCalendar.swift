//
//  StudyCalendar.swift
//  About You's calendar: today's date with the topics covered (a card), and a month calendar sheet in the style of
//  Apple's Calendar that shows the topics studied on each day instead of events. A year of history is reachable.
//  Streak freezes in hand are shown in both.
//

import SwiftUI

private let calendarAccent = Color.red
/// Custom on purpose: the system purple is too light for white 12 pt text on it (contrast), this one passes
private let topicChip = Color(red: 150/255, green: 52/255, blue: 190/255)
private let freezeBlue = Color.cyan

/// The date as a big calendar tile, the topics of the day under it, and the freezes in hand.
struct CalendarTodayContent: View {
    @ObservedObject var progress: StudyProgressManager

    var body: some View {
        let today = Date()
        let record = progress.record(for: today)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(today.formatted(.dateTime.weekday(.abbreviated)))
                    .foregroundStyle(calendarAccent)
                Text(today.formatted(.dateTime.month(.abbreviated)))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .scaledFont(size: 30, weight: .bold)
            Text(today.formatted(.dateTime.day()))
                .scaledFont(size: 96, weight: .semibold)
                .foregroundStyle(.white.opacity(0.92))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .padding(.top, -14)
            Divider().overlay(Color.white.opacity(0.12))
            if let topics = record?.topics, !topics.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(topics, id: \.self) { topic in
                        HStack(spacing: 10) {
                            Capsule().fill(topicChip).frame(width: 4, height: 22)
                            Text(topic).scaledFont(size: 19).foregroundStyle(.white).lineLimit(2)
                        }
                    }
                }
            } else {
                Text("Nothing studied yet today.")
                    .scaledFont(size: 18)
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer(minLength: 0)
            FreezeBadge(count: progress.freezesAvailable, streak: progress.streakDays)
        }
    }
}

/// "1 streak freeze" with a snowflake, and the streak it protects
struct FreezeBadge: View {
    let count: Int
    let streak: Int
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "snowflake")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(freezeBlue)
            VStack(alignment: .leading, spacing: 1) {
                Text(count == 1 ? "1 streak freeze" : "\(count) streak freezes")
                    .scaledFont(size: 16, weight: .semibold)
                    .foregroundStyle(.white)
                Text(streak > 0 ? "\(streak)-day streak · a freeze is earned every 7 days" : "A freeze is earned every 7 days in a row")
                    .scaledFont(size: 12)
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// The month calendar sheet, laid out like Apple's Calendar app: a full-width month grid of equal cells, the day number at the
/// top of each cell (today's in a red circle), what was studied inside it, and the chosen day's topics under the grid. The date
/// work is Foundation's `Calendar` (month interval, first weekday, today and day comparisons). A year back and a year ahead.
struct StudyCalendarSheet: View {
    @ObservedObject private var progress = StudyProgressManager.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.appReduceMotion) private var reduceMotion
    @State private var monthOffset = 0
    @State private var selected: Date?
    /// The least height the upright layout needs; it grows with the text, so large text scrolls instead of being cut off
    @ScaledMetric private var roomNeeded: CGFloat = 560

    /// Opens on the month of `day`, with that day chosen
    init(day: Date = Date()) {
        let calendar = Calendar.current
        let months = calendar.dateComponents([.month], from: calendar.dateInterval(of: .month, for: Date())?.start ?? Date(),
                                             to: calendar.dateInterval(of: .month, for: day)?.start ?? day).month ?? 0
        _monthOffset = State(initialValue: months)
        _selected = State(initialValue: day)
    }

    private let calendar = Calendar.current
    private let maxBack = 12
    private let maxForward = 12

    private var monthStart: Date {
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: Date())) ?? Date()
        return calendar.date(byAdding: .month, value: monthOffset, to: thisMonth) ?? thisMonth
    }

    /// The closed Duo on its side: the column beside the month is narrower there, so the days keep room for their names
    private var shortDuo: Bool { DeviceKind.isDuo && verticalSizeClass == .compact }

    private var weekdaySymbols: [String] {
        let symbols = calendar.shortWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    /// Six whole weeks starting on the week of the 1st, as Apple's Calendar draws a month: days of the neighbouring months fill the
    /// first and last rows
    private var cells: [Date] {
        guard let interval = calendar.dateInterval(of: .month, for: monthStart),
              let firstWeek = calendar.dateInterval(of: .weekOfYear, for: interval.start)?.start else { return [] }
        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0, to: firstWeek) }
    }

    private var oldestAllowed: Date {
        calendar.date(byAdding: .year, value: -1, to: calendar.startOfDay(for: Date())) ?? Date()
    }

    private var canGoBack: Bool { monthOffset > -maxBack }
    private var canGoForward: Bool { monthOffset < maxForward }

    private func step(_ delta: Int) {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.25)) {
            monthOffset = max(-maxBack, min(maxForward, monthOffset + delta))
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if verticalSizeClass == .compact {
                    // Landscape is short: the month grid takes the right side at the full height, and the month, the
                    // freezes and the chosen day's topics are in a column beside it, which scrolls if it must
                    HStack(alignment: .top, spacing: 16) {
                        ScrollView(showsIndicators: false) {
                            VStack(alignment: .leading, spacing: 12) {
                                // The month on its own line, so its name is never cut short beside the buttons
                                monthTitle
                                monthControls
                                FreezeBadge(count: progress.freezesAvailable, streak: progress.streakDays)
                                dayDetail.fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(width: shortDuo ? 224 : 300)
                        monthGrid.frame(maxHeight: .infinity)
                    }
                    .padding(.horizontal, shortDuo ? 12 : 20)
                } else {
                    // In a scroll view, so the month starts under the title bar whatever height the sheet first offers:
                    // a page sheet opened on an iPad on its side offered too little and pushed the month up behind the bar.
                    // The grid takes the height left over; with less room than it needs, the sheet scrolls
                    GeometryReader { sheet in
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 12) {
                                header.padding(.horizontal, 20)
                                FreezeBadge(count: progress.freezesAvailable, streak: progress.streakDays).padding(.horizontal, 20)
                                // The month grid fills the sheet's width, as in Apple's Calendar
                                // On the Duo and iPad it keeps the same margins as the cards above and below it; a narrow
                                // phone gives the days the extra width
                                monthGrid.padding(.horizontal, UIDevice.current.userInterfaceIdiom == .phone && !DeviceKind.isDuo ? 12 : 20)
                                dayDetail.fixedSize(horizontal: false, vertical: true).padding(.horizontal, 20)
                            }
                            .frame(height: max(sheet.size.height, roomNeeded), alignment: .top)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                    }
                }
            }
            // The closed Duo's sheet scrolls, so it runs to the bottom edge instead of cutting the day's card short of it
            .padding(.bottom, DeviceKind.isDuo ? 0 : 16)
            .navigationTitle("Calendar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close")
                }
            }
        }
        .tint(.white)
        .preferredColorScheme(.dark)
        .presentationBackground(.regularMaterial)
    }

    /// Weekday names over the month grid, in an inset block with rounded, outlined corners so all four corners show
    private var monthGrid: some View {
        VStack(spacing: 0) {
            weekdayRow
            grid
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.16), lineWidth: 0.5) }
        }
    }

    // MARK: Header

    /// The month and year on the left; on the right one control, as in Apple's Calendar: back, Today, forward in a single glass pill
    private var header: some View {
        HStack(spacing: 12) {
            monthTitle
            Spacer(minLength: 4)
            monthControls
        }
    }

    private var monthTitle: some View {
        Text("\(Text(monthStart.formatted(.dateTime.month(.wide))).fontWeight(.bold))\(Text(" " + monthStart.formatted(.dateTime.year())).fontWeight(.regular))")
            .scaledFont(size: sizeClass == .compact ? 28 : 34)
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .contentTransition(.numericText())
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : AppMotionSystem.snappy, value: monthOffset)
    }

    /// Back, Today and forward as three independent glass buttons
    private var monthControls: some View {
        HStack(spacing: sizeClass == .compact ? 6 : 10) {
            Button { step(-1) } label: { Image(systemName: "chevron.left").frame(width: 24, height: 24) }
                .buttonBorderShape(.circle)
                .disabled(!canGoBack)
                .accessibilityLabel("Previous Month")
            Button {
                withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth) {
                    monthOffset = 0
                    selected = Date()
                }
            } label: {
                Text("Today").lineLimit(1).fixedSize()
            }
                .buttonBorderShape(.capsule)
            Button { step(1) } label: { Image(systemName: "chevron.right").frame(width: 24, height: 24) }
                .buttonBorderShape(.circle)
                .disabled(!canGoForward)
                .accessibilityLabel("Next Month")
        }
        .litmusGlassButton()
        .controlSize(sizeClass == .compact ? .regular : .large)
        .fixedSize()
    }

    /// Weekday names in the day numbers' own right-aligned column, as in Apple's Calendar
    private var weekdayRow: some View {
        HStack(spacing: 0) {
            ForEach(weekdaySymbols, id: \.self) { symbol in
                Text(symbol)
                    .scaledFont(size: 17)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, shortDuo ? 4 : 10)
                    .padding(.vertical, 6)
            }
        }
    }

    // MARK: Grid

    private var grid: some View {
        let days = cells
        let rows = max(1, days.count / 7)
        return GeometryReader { geo in
            let rowHeight = geo.size.height / CGFloat(rows)
            let cellWidth = geo.size.width / 7
            VStack(spacing: 0) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { column in
                            // Seven equal columns, whatever a day holds
                            dayCell(days[row * 7 + column], isFirstCell: row == 0 && column == 0, cellWidth: cellWidth)
                                .frame(width: cellWidth)
                        }
                    }
                    .frame(height: rowHeight)
                    // The lines between the seven days are drawn once for the row, over the cells, so no day can cover one
                    .overlay(alignment: .leading) {
                        ForEach(1..<7, id: \.self) { column in
                            Rectangle().fill(Color.white.opacity(0.12)).frame(width: 0.5)
                                .offset(x: cellWidth * CGFloat(column))
                        }
                    }
                    .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.16)).frame(height: 0.5) }
                }
            }
        }
        .frame(minHeight: verticalSizeClass == .compact ? 150 : 300, maxHeight: .infinity)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.2), value: monthOffset)
    }

    /// One dot for each topic studied (up to three), drawn just below the day number
    @ViewBuilder
    private func topicDots(count: Int, show: Bool, flame: Bool = false) -> some View {
        if show {
            HStack(spacing: 3) {
                if flame { goalFlame.scaleEffect(0.8).frame(width: 11, height: 8) }
                // Two dots beside the flame: with three the row ran to the edge of a phone's day
                ForEach(0..<min(count, flame ? 2 : 3), id: \.self) { _ in
                    Circle().fill(topicChip).frame(width: 6, height: 6)
                }
            }
            .offset(y: 9)
        }
    }

    private func dayCell(_ day: Date, isFirstCell: Bool, cellWidth: CGFloat) -> some View {
        let inMonth = calendar.isDate(day, equalTo: monthStart, toGranularity: .month)
        let isToday = calendar.isDateInToday(day)
        let isSelected = selected.map { calendar.isDate($0, inSameDayAs: day) } ?? false
        let isFuture = day > Date() && !isToday
        let topics = progress.record(for: day)?.topics ?? []
        let frozen = progress.isFrozen(day)
        // The flame the weekly tiles show, kept on the day so past weeks still tell which days filled the goal
        let reached = !isFuture && progress.goalProgress(on: day).met
        let beyondRange = day < oldestAllowed
        // The 1st of a month (and the first cell) carry the month too: "1 Nov", "1 Dec"
        // A narrow day on the Duo shows the number alone: "29 Nov" was cut to "29..."
        let showsMonth = (isFirstCell || calendar.component(.day, from: day) == 1) && !(DeviceKind.isDuo && cellWidth < 56)
        let number = showsMonth ? day.formatted(.dateTime.day().month(.abbreviated)) : day.formatted(.dateTime.day())
        return Button {
            guard !isFuture, !beyondRange else { return }
            withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : AppMotionSystem.snappy) { selected = day }
        } label: {
            VStack(alignment: .trailing, spacing: 3) {
                HStack(spacing: 4) {
                    if frozen { Image(systemName: "snowflake").font(.system(size: 12, weight: .bold)).foregroundStyle(freezeBlue) }
                    Spacer(minLength: 0)
                    // As in Apple's Calendar, a circle holds the day number only: on the 1st the month sits beside it
                    let circled = isToday || isSelected
                    Text(circled ? day.formatted(.dateTime.day()) : number)
                        .scaledFont(size: 17, weight: isToday ? .semibold : .regular)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        // Today: a dark number in a red circle; a chosen day: a soft circle; days of other months are dimmed
                        .foregroundStyle(isToday ? Color.black : (inMonth || isSelected ? Color.white : Color.white.opacity(0.35)))
                        .padding(.horizontal, circled ? 6 : 0)
                        .frame(minWidth: 30, minHeight: 30)
                        .background {
                            if isToday { Circle().fill(calendarAccent) }
                            else if isSelected { Circle().fill(Color.white.opacity(0.22)) }
                        }
                        // The dots sit centred under the day number (as in Apple's Calendar), not at the cell's edge
                        .overlay(alignment: .bottom) { topicDots(count: topics.count, show: cellWidth < 90, flame: reached && cellWidth < 60) }
                    if circled && showsMonth {
                        Text(day.formatted(.dateTime.month(.abbreviated)))
                            .scaledFont(size: 17, weight: isToday ? .semibold : .regular)
                            .foregroundStyle(inMonth || isSelected ? Color.white : Color.white.opacity(0.35))
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .padding(.trailing, 4)
                if cellWidth < 90 {
                    // The dots are drawn under the number above; this keeps their row of space
                    Color.clear.frame(height: 6)
                } else {
                    // What was studied, as a full-width bar across the cell, like an event in Apple's Calendar; any more are counted at its end
                    if let first = topics.first {
                        HStack(spacing: 4) {
                            Text(first).lineLimit(1)
                            if topics.count > 1 { Text("+\(topics.count - 1)").scaledFont(size: 12, weight: .bold).fixedSize() }
                        }
                        .scaledFont(size: 14, weight: .medium)
                        .foregroundStyle(Color(red: 0.86, green: 0.65, blue: 1.0))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(topicChip.opacity(0.45), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .padding(.horizontal, 3)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // In the corner on its own, level with the number, so it never changes how wide a day is. A phone's cells are
            // too narrow for that (it ran into today's circle), so there the flame sits under the number with the dots
            .overlay(alignment: .topLeading) {
                if reached && cellWidth >= 60 { goalFlame.padding(.leading, 7).padding(.top, 5 + 8) }
            }
            .clipped()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffectDisabled()
        .opacity(beyondRange ? 0.3 : (isFuture ? 0.6 : 1))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityLabel(spokenDay(day, topics: topics, frozen: frozen, reached: reached))
    }

    private func spokenDay(_ day: Date, topics: [String], frozen: Bool, reached: Bool) -> String {
        var words = day.formatted(.dateTime.weekday(.wide).day().month(.wide))
        words += topics.isEmpty ? ", nothing studied" : ", studied " + topics.joined(separator: ", ")
        if frozen { words += ", streak freeze used" }
        if reached { words += ", daily goal reached" }
        return words
    }

    /// The streak flame, small, in the corner of a day that filled its goal
    private var goalFlame: some View {
        Image(systemName: "flame.fill")
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(LinearGradient(colors: [Color(red: 255/255, green: 149/255, blue: 0), Color(red: 232/255, green: 38/255, blue: 44/255)],
                                            startPoint: .top, endPoint: .bottom))
            .accessibilityHidden(true)
    }

    // MARK: Selected day

    private var dayDetail: some View {
        let day = selected ?? Date()
        let record = progress.record(for: day)
        let concepts = record?.explained.count ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            // In the narrow column the count goes under the date
            let heading = shortDuo ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout())
            heading {
                Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .scaledFont(size: 18, weight: .semibold).foregroundStyle(.white)
                if !shortDuo { Spacer() }
                if concepts > 0 {
                    Text("\(concepts) \(concepts == 1 ? "concept" : "concepts") explained")
                        .scaledFont(size: 14).foregroundStyle(.white.opacity(0.7))
                }
            }
            if progress.goalProgress(on: day).met, day <= Date() {
                HStack(spacing: 6) {
                    goalFlame
                    Text("Daily goal reached").scaledFont(size: 15, weight: .medium).foregroundStyle(.white.opacity(0.85))
                }
            }
            if let topics = record?.topics, !topics.isEmpty {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(topics, id: \.self) { topic in
                            HStack(spacing: 8) {
                                Circle().fill(topicChip).frame(width: 8, height: 8)
                                Text(topic).scaledFont(size: 16).foregroundStyle(.white).lineLimit(shortDuo ? 2 : 1)
                            }
                        }
                    }
                }
                .frame(maxHeight: 88)
            } else {
                Text(progress.isFrozen(day) ? "A streak freeze covered this day." : "Nothing studied this day.")
                    .scaledFont(size: 16).foregroundStyle(.white.opacity(0.6))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentTransition(.opacity)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.22), value: selected)
    }
}

/// This week as a strip of the calendar, opened from a day in Weekly Streaks: the seven days, and under them what
/// was studied on the chosen one.
struct WeekStudySheet: View {
    @State var selected: Date
    @ObservedObject private var progress = StudyProgressManager.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appReduceMotion) private var reduceMotion

    private let calendar = Calendar.current
    /// The sheet's size now, and its height at rest (half), which tell how far it has been pulled up
    @State private var sheetSize = CGSize.zero
    @State private var restHeight: CGFloat = 0

    /// 0 at half height, 1 once pulled up by 120 pt: how much of the right-hand column the week has to leave free
    private var pulledUp: CGFloat { min(1, max(0, (sheetSize.height - restHeight) / 120)) }

    private var week: [Date] {
        let start = Calendar(identifier: .gregorian).dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        NavigationStack {
            GeometryReader { sheet in
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 4) {
                        ForEach(week, id: \.self) { day in dayCell(day) }
                    }
                    ScrollView(showsIndicators: false) { detail }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                // The closed Duo keeps a column free on the right. At half height only Close is up there, so the week is
                // centred on the whole sheet; pulled up, Close and the status bar run down that side, so the week draws
                // in from them, in step with the finger rather than jumping when the drag ends
                .padding(.trailing, DeviceKind.isDuo ? sheet.safeAreaInsets.trailing * pulledUp : 0)
                .ignoresSafeArea(.container, edges: DeviceKind.isDuo ? .horizontal : [])
            }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                // A new width (folded or unfolded) starts again from the height it has then
                restHeight = size.width == sheetSize.width ? min(restHeight, size.height) : size.height
                sheetSize = size
            }
            .navigationTitle("This Week")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close")
                }
            }
        }
        .tint(.white)
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .presentationBackground(.regularMaterial)
    }

    private func dayCell(_ day: Date) -> some View {
        let isToday = calendar.isDateInToday(day)
        let isSelected = calendar.isDate(day, inSameDayAs: selected)
        let isFuture = day > Date() && !isToday
        let count = progress.record(for: day)?.topics.count ?? 0
        return Button {
            withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.2)) { selected = day }
        } label: {
            VStack(spacing: 6) {
                Text(day.formatted(.dateTime.weekday(.abbreviated)))
                    .scaledFont(size: 14)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(day.formatted(.dateTime.day()))
                    .scaledFont(size: 19, weight: isToday ? .semibold : .regular)
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background {
                        if isToday { Circle().fill(calendarAccent) }
                        else if isSelected { Circle().fill(Color.white.opacity(0.22)) }
                    }
                    .overlay { if isSelected { Circle().stroke(Color.white, lineWidth: 1.5) } }
                // A dot for each topic studied, as in the month calendar; a snowflake where a freeze was used
                HStack(spacing: 3) {
                    if progress.isFrozen(day) { Image(systemName: "snowflake").font(.system(size: 9, weight: .bold)).foregroundStyle(freezeBlue) }
                    ForEach(0..<min(count, 3), id: \.self) { _ in Circle().fill(topicChip).frame(width: 6, height: 6) }
                }
                .frame(height: 10)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isFuture ? 0.4 : 1)
        .disabled(isFuture)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide).day().month(.wide))), \(count) \(count == 1 ? "topic" : "topics") studied")
    }

    /// The chosen day's study time against its daily goal, said the same way as its ring on Home
    @ViewBuilder
    private var goalSummary: some View {
        let day = progress.goalProgress(on: selected)
        let fraction = min(1, day.minutes / Double(day.goal))
        let isToday = calendar.isDateInToday(selected)
        let line = day.met ? "Daily goal filled: this day has a flame"
            : progress.isFrozen(selected) ? "A streak freeze covered this day"
            : isToday ? "\(GoalText.duration(max(1, day.goal - Int(day.minutes.rounded())))) more fills today's goal"
            : "The daily goal wasn't filled"
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Daily goal").scaledFont(size: 15, weight: .semibold).foregroundStyle(.white)
                Spacer(minLength: 8)
                Text("\(GoalText.duration(Int(day.minutes.rounded()))) of \(GoalText.duration(day.goal))")
                    .scaledFont(size: 15).foregroundStyle(.white.opacity(0.75))
            }
            GoalBar(fraction: fraction, height: 10)
            Label(line, systemImage: day.met ? "flame.fill" : progress.isFrozen(selected) ? "snowflake" : "flame")
                .scaledFont(size: 15, weight: .medium)
                .foregroundStyle(day.met ? Color.orange : progress.isFrozen(selected) ? freezeBlue : .white.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var detail: some View {
        let record = progress.record(for: selected)
        let concepts = record?.explained.count ?? 0
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(selected.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .scaledFont(size: 18, weight: .semibold).foregroundStyle(.white)
                Spacer()
                if concepts > 0 {
                    Text("\(concepts) \(concepts == 1 ? "concept" : "concepts") explained")
                        .scaledFont(size: 14).foregroundStyle(.white.opacity(0.7))
                }
            }
            goalSummary
            Divider()
            if let topics = record?.topics, !topics.isEmpty {
                ForEach(topics, id: \.self) { topic in
                    HStack(spacing: 10) {
                        Capsule().fill(topicChip).frame(width: 4, height: 22)
                        Text(topic).scaledFont(size: 17).foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                Text("Nothing studied this day.")
                    .scaledFont(size: 16).foregroundStyle(.white.opacity(0.6))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentTransition(.opacity)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.22), value: selected)
    }
}
