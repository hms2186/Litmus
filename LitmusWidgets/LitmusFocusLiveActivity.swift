//
//  LitmusFocusLiveActivity.swift
//  The focus timer as a Live Activity, drawn like a pit-wall timing tower.
//
//  - The countdown and the three sector bars are driven by time itself (`Text(timerInterval:)`, `ProgressView(timerInterval:)`),
//    so they keep running with the app in the background and cost no updates.
//  - The bars are the circuit's sectors, red, blue and yellow, as in the app's track; each one ends on a coin checkpoint.
//  - The Lock Screen card is Liquid Glass: a light tint lets the system's glass through, and the chips and the tyre
//    badge are glass of their own, grouped in one container so they blend as they sit close.
//

import WidgetKit
import SwiftUI
import ActivityKit

private enum Paint {
    static let sectorRed = Color(red: 255/255, green: 38/255, blue: 48/255)
    static let sectorBlue = Color(red: 38/255, green: 178/255, blue: 244/255)
    static let sectorYellow = Color(red: 255/255, green: 204/255, blue: 20/255)
    static let coin = Color(red: 255/255, green: 197/255, blue: 59/255)
    static let ink = Color(red: 10/255, green: 10/255, blue: 12/255)

    static func tyre(_ compound: String) -> Color {
        switch compound.lowercased() {
        case "soft": return Color(red: 255/255, green: 38/255, blue: 48/255)
        case "medium": return Color(red: 255/255, green: 210/255, blue: 0/255)
        case "hard": return .white
        case "intermediate": return Color(red: 57/255, green: 181/255, blue: 74/255)
        case "wet": return Color(red: 0/255, green: 140/255, blue: 255/255)
        default: return .white
        }
    }
}

struct LitmusFocusLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusTimerAttributes.self) { context in
            LockScreenTimer(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(Paint.ink.opacity(0.62))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                // Expanded (HIG: wrap content tightly around the camera, only what is needed at a glance): the tyre on
                // the left, the time left on the right with a width of its own so the system never cuts it to "4...",
                // and the topic with the sector bars below, where there is room for it to wrap
                DynamicIslandExpandedRegion(.leading) {
                    // Centred on the time's own height, so the book sits level with the digits
                    StudyingMark(size: 26)
                        .frame(height: 36, alignment: .center)
                }
                DynamicIslandExpandedRegion(.trailing, priority: 1) {
                    VStack(alignment: .trailing, spacing: 0) {
                        CountdownText(state: context.state, size: 30, alignment: .trailing)
                            .frame(width: 104, height: 36, alignment: .trailing)
                        // The unit the digits are in: minutes and seconds
                        TimeUnitCaption(size: 11)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    // The island gives the bottom region only so much height, and the bars are its last row, so a taller stack cut
                    // the coins and the flag off at the bottom. Tighter spacing and a slightly smaller bar row keep all of it in view,
                    // and the same side margins keep the car at the start and the flag at the end clear of the rounded corners.
                    VStack(alignment: .leading, spacing: 4) {
                        Text(context.state.topicTitle)
                            .font(.system(.footnote, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        SessionInfo(state: context.state)
                        SectorBars(state: context.state, height: 5, showsCar: true, tyre: Paint.tyre(context.attributes.tyreCompound), iconWidth: 18, carWidth: 34)
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 4)
                }
            } compactLeading: {
                StudyingMark(size: 15)
            } compactTrailing: {
                // Right-aligned in its slot, so the time ends where the island's edge does and is not pulled to the left
                CountdownText(state: context.state, size: 14, alignment: .trailing)
                    .frame(width: 50, alignment: .trailing)
            } minimal: {
                Image(systemName: "flag.checkered")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Paint.sectorYellow)
            }
            .keylineTint(Paint.sectorRed)
        }
    }
}

// MARK: - What the time means

/// "25 min session · ends 10:27 PM": the length and the clock time it ends, which the countdown alone does not say.
/// Paused, there is no end time to promise, so it says so.
private struct SessionInfo: View {
    let state: FocusTimerAttributes.ContentState
    var subject: String = ""

    private var minutes: Int { max(1, Int((Double(state.totalSeconds) / 60).rounded())) }

    var body: some View {
        HStack(spacing: 4) {
            if !subject.isEmpty { Text(subject + " ·") }
            Text("\(minutes) min session ·")
            if state.isPaused {
                Text("Paused")
            } else {
                Text("ends") + Text(" ") + Text(state.endTime, style: .time)
            }
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.white.opacity(0.7))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

/// The unit the digits are in. With the screen dimmed only the minutes show, so only they are named.
private struct TimeUnitCaption: View {
    let size: CGFloat
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        Text(dimmed ? "min" : "min : sec")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(.white.opacity(0.6))
    }
}

// MARK: - Lock Screen

/// The Lock Screen card, laid out like a trip-progress card: the time left as the headline with the topic beneath it
/// and the engineer on the right, then one progress line along the bottom with a coin at each checkpoint, a flag at the
/// end and the car riding on the line at the point the timer has reached. Only what a glance needs: the time, the topic
/// and how far along it is. (HIG: keep a Live Activity to what people need at a glance.)
private struct LockScreenTimer: View {
    let attributes: FocusTimerAttributes
    let state: FocusTimerAttributes.ContentState

    private var subject: String {
        let subject = attributes.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        return subject.isEmpty ? "Focus" : subject
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                // The headline: the time in the accent colour with its unit, the subject and length under it
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        CountdownText(state: state, size: 34)
                        TimeUnitCaption(size: 12)
                    }
                    SessionInfo(state: state, subject: subject)
                }
                Spacer(minLength: 0)
                FocusEngineer(height: 46)
            }
            // The topic has the whole width and as many lines as it needs, so it is never cut off with dots
            Text(state.topicTitle)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(3)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            SectorBars(state: state, height: 6, showsCar: true, tyre: Paint.tyre(attributes.tyreCompound))
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 12)
    }
}

/// The engineer, the picture on the right of the card.
private struct FocusEngineer: View {
    var height: CGFloat = 62

    var body: some View {
        Image("focus_boy")
            .resizable()
            .scaledToFit()
            .frame(height: height)
            .accessibilityHidden(true)
    }
}

// MARK: - Pieces

/// The remaining time. While running it counts down by itself; paused, it shows the time that was left.
/// With the screen dimmed (Always On) the system blanks the seconds ("34:--"), so only the minutes are shown then; when
/// the screen wakes the seconds slide out beside them.
private struct CountdownText: View {
    let state: FocusTimerAttributes.ContentState
    let size: CGFloat
    var alignment: Alignment = .leading
    @Environment(\.isLuminanceReduced) private var dimmed

    /// A fixed range for the system's timer text. A range built from "now" on each draw is a different value every time
    /// the view is drawn, which made the digits jump when the system redrew the card (Always On in particular).
    private var range: ClosedRange<Date> {
        let lower = min(state.startTime, state.endTime)
        return lower...max(state.endTime, lower.addingTimeInterval(1))
    }

    /// Whole minutes, rounded up: "1 min" for anything under a minute still to go, never "0 min" while the timer runs
    /// (the Clock app's timer rounds the same way when it shows minutes only).
    private var minutesLeft: Int {
        if state.isPaused { return (state.secondsRemaining + 59) / 60 }
        return max(1, Int(ceil(state.endTime.timeIntervalSinceNow / 60)))
    }

    /// The same countdown run 59 seconds long, so that its minutes are the rounded-up ones. Only the minutes are shown
    /// from it (when the screen is dimmed), so the extra seconds are never seen.
    private var dimmedRange: ClosedRange<Date> {
        range.lowerBound...range.upperBound.addingTimeInterval(59)
    }

    /// The widths of the digits and the colon in this font, so the card can show just the minutes or the whole time
    private var widths: (minutes: CGFloat, full: CGFloat) {
        let font = UIFont.monospacedDigitSystemFont(ofSize: size, weight: .heavy)
        func width(_ text: String) -> CGFloat { (text as NSString).size(withAttributes: [.font: font]).width }
        let digits = String(minutesLeft).count
        let minutes = ceil(width("0") * CGFloat(digits))
        return (minutes, ceil(minutes + width(":") + width("0") * 2))
    }

    var body: some View {
        let w = widths
        Group {
            if state.isPaused {
                Text(String(format: "%d:%02d", dimmed ? minutesLeft : state.secondsRemaining / 60, state.secondsRemaining % 60))
            } else {
                Text(timerInterval: dimmed ? dimmedRange : range, pauseTime: nil, countsDown: true, showsHours: false)
            }
        }
        .font(.system(size: size, weight: .heavy).monospacedDigit())
        .foregroundStyle(Paint.sectorYellow)
        .lineLimit(1)
        .multilineTextAlignment(.leading)
        // The text gets exactly the width of the whole time; the box around it is then cut to the minutes when dimmed
        .frame(width: w.full, alignment: .leading)
        .frame(width: dimmed ? w.minutes : w.full, alignment: .leading)
        .clipped()
        .animation(.smooth(duration: 0.45), value: dimmed)
        .contentTransition(.identity)
    }
}

/// Three bars, one per sector of the circuit, each filling during its third of the timer and ending on a coin (the last
/// on the chequered flag). On the Lock Screen the car rides on the line at the point the timer has reached.
private struct SectorBars: View {
    let state: FocusTimerAttributes.ContentState
    let height: CGFloat
    var showsCar = false
    var tyre: Color = .white
    /// The checkpoint marks and the car are a little smaller in the Dynamic Island, which has less height to give
    var iconWidth: CGFloat = 24
    var carWidth: CGFloat = 40
    @Environment(\.isLuminanceReduced) private var dimmed

    private let colors = [Paint.sectorRed, Paint.sectorBlue, Paint.sectorYellow]
    private static let spacing: CGFloat = 8

    /// How far through the timer it is as this view is drawn: from the clock while it runs, as it stood while paused.
    private var progress: Double {
        if state.isPaused { return min(1, max(0, state.lapProgress)) }
        let total = max(1, state.endTime.timeIntervalSince(state.startTime))
        return min(1, max(0, Date.now.timeIntervalSince(state.startTime) / total))
    }

    /// Where the timer will be in a few seconds. The card is redrawn with a fresh state every few seconds, and the car glides
    /// to this point over that time, so it keeps moving between redraws instead of standing still.
    private static let lead: TimeInterval = 5
    private var leadProgress: Double {
        if state.isPaused { return progress }
        let total = max(1, state.endTime.timeIntervalSince(state.startTime))
        return min(1, max(0, Date.now.addingTimeInterval(Self.lead).timeIntervalSince(state.startTime) / total))
    }

    /// The car's centre: sector by sector, then along that sector's bar.
    private func carCentre(in width: CGFloat) -> CGFloat {
        let segment = (width - 2 * Self.spacing) / 3
        let bar = max(1, segment - iconWidth - Self.spacing)
        let p = leadProgress * 3
        let sector = min(2, Int(p))
        let fraction = min(1, max(0, p - Double(sector)))
        // The line starts and ends flush with the text above it, so at the start the car stands on the line's first
        // stretch with its nose at the edge, instead of the line being pushed in to make room for it
        return max(carWidth / 2, CGFloat(sector) * (segment + Self.spacing) + bar * CGFloat(fraction))
    }

    var body: some View {
        HStack(spacing: Self.spacing) {
            ForEach(0..<3, id: \.self) { index in
                HStack(spacing: Self.spacing) {
                    bar(index)
                    if index == 2 { FinishFlag(size: iconWidth, passed: progress >= 1) }
                    else { CoinMark(size: iconWidth, passed: progress * 3 >= Double(index + 1)) }
                }
            }
        }
        // The car sits on the line (centred on it), where the timer has reached
        .overlay(alignment: .leading) {
            if showsCar {
                GeometryReader { geo in
                    // The same car as on the timer screen's track
                    F1CarView(ring: tyre, running: !state.isPaused, width: carWidth)
                        .position(x: carCentre(in: geo.size.width), y: geo.size.height / 2)
                        .animation(dimmed || state.isPaused ? nil : .linear(duration: Self.lead), value: leadProgress)
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Three checkpoints, one coin each")
    }

    @ViewBuilder
    private func bar(_ sector: Int) -> some View {
        let total = state.endTime.timeIntervalSince(state.startTime)
        let from = state.startTime.addingTimeInterval(total * Double(sector) / 3)
        let to = state.startTime.addingTimeInterval(total * Double(sector + 1) / 3)
        Group {
            if state.isPaused {
                // A paused timer cannot run a bar on its own: show how far it got
                ProgressView(value: min(1, max(0, state.lapProgress * 3 - Double(sector))))
                    .progressViewStyle(.linear)
            } else {
                ProgressView(timerInterval: from...max(to, from.addingTimeInterval(1)), countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .progressViewStyle(.linear)
            }
        }
        .tint(colors[sector])
        .frame(height: height)
    }
}

/// The study book from the timer screen's "Studying" label, in the same gold.
private struct StudyingMark: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "book.fill")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(Paint.sectorYellow)
            .accessibilityLabel("Studying")
    }
}

/// The app's coin (as in its coin badge): a gold disc with a darker face and a "$", the checkpoint at the end of each sector.
/// Once the car has passed it, it turns into the green tick the timer screen shows.
private struct CoinMark: View {
    let size: CGFloat
    var passed = false

    var body: some View {
        ZStack {
            if passed {
                PassedMark(size: size)
            } else {
                Circle().fill(Color(red: 255/255, green: 197/255, blue: 89/255))
                Circle().fill(Color(red: 176/255, green: 119/255, blue: 13/255)).padding(size * 0.09)
                Text("$")
                    .font(.system(size: size * 0.5, weight: .bold))
                    .foregroundStyle(Color(red: 255/255, green: 214/255, blue: 130/255))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The green tick of a checkpoint that has been passed, as on the timer screen.
private struct PassedMark: View {
    let size: CGFloat
    private let green = Color(red: 46/255, green: 204/255, blue: 113/255)

    var body: some View {
        ZStack {
            Circle().fill(green.opacity(0.25))
            Circle().stroke(green, lineWidth: max(2, size * 0.09)).padding(size * 0.05)
            Image(systemName: "checkmark")
                .font(.system(size: size * 0.5, weight: .bold))
                .foregroundStyle(green)
        }
    }
}

/// The chequered flag that ends the last sector.
private struct FinishFlag: View {
    let size: CGFloat
    var passed = false

    var body: some View {
        Group {
            if passed {
                PassedMark(size: size)
            } else {
                // Fills its square, so the flag ends where the time above it ends
                Image(systemName: "flag.checkered")
                    .font(.system(size: size * 0.95, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The tyre compound as a ring in its colour with the compound's letter.
private struct TyreBadge: View {
    let compound: String
    var compact = false

    var body: some View {
        let size: CGFloat = compact ? 20 : 34
        ZStack {
            // A plain dark disc, not glass: glass has nothing behind it on the black island, so the badge vanished there
            Circle().fill(Color(white: 0.14))
            Circle().stroke(Paint.tyre(compound), lineWidth: compact ? 3 : 4.5)
            Text(String(compound.prefix(1)).uppercased())
                .font(.system(size: size * 0.42, weight: .heavy))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("\(compound) tyres")
    }
}
