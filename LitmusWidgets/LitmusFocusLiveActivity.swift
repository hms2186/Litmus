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
                    HStack(spacing: 8) {
                        StudyingMark(size: 20)
                        TyreBadge(compound: context.attributes.tyreCompound)
                    }
                }
                DynamicIslandExpandedRegion(.trailing, priority: 1) {
                    CountdownText(state: context.state, size: 30)
                        .frame(width: 104, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(context.state.topicTitle)
                            .font(.system(.subheadline, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        SectorBars(state: context.state, height: 6)
                    }
                    .padding(.top, 2)
                }
            } compactLeading: {
                HStack(spacing: 5) {
                    StudyingMark(size: 13)
                    TyreBadge(compound: context.attributes.tyreCompound, compact: true)
                }
            } compactTrailing: {
                CountdownText(state: context.state, size: 14)
                    .frame(maxWidth: 54)
            } minimal: {
                Image(systemName: "flag.checkered")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Paint.sectorYellow)
            }
            .keylineTint(Paint.sectorRed)
        }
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
        VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    // The headline, like "1 min until pickup": the time in the accent colour, then what it is
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        CountdownText(state: state, size: 34)
                            .frame(width: 112, alignment: .leading)
                        Text("left · \(subject)")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(1)
                    }
                    Text(state.topicTitle)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                FocusEngineer(height: 62)
            }

            SectorBars(state: state, height: 6, showsCar: true, tyre: Paint.tyre(attributes.tyreCompound))
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 14)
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
private struct CountdownText: View {
    let state: FocusTimerAttributes.ContentState
    let size: CGFloat
    /// With the screen dimmed (Always On) the glow is dropped, so the digits stay crisp
    @Environment(\.isLuminanceReduced) private var dimmed

    /// A fixed range for the system's timer text. A range built from "now" on each draw is a different value every time
    /// the view is drawn, which made the digits jump when the system redrew the card (Always On in particular).
    private var range: ClosedRange<Date> {
        let lower = min(state.startTime, state.endTime)
        return lower...max(state.endTime, lower.addingTimeInterval(1))
    }

    var body: some View {
        Group {
            if state.isPaused {
                Text(String(format: "%d:%02d", state.secondsRemaining / 60, state.secondsRemaining % 60))
            } else {
                Text(timerInterval: range, pauseTime: nil, countsDown: true, showsHours: false)
            }
        }
        .font(.system(size: size, weight: .heavy).monospacedDigit())
        .foregroundStyle(Paint.sectorYellow)
        .multilineTextAlignment(.leading)
        .minimumScaleFactor(0.6)
        .lineLimit(1)
        .contentTransition(.identity)
        .transaction { $0.animation = nil }
    }
}

/// Three bars, one per sector of the circuit, each filling during its third of the timer and ending on a coin (the last
/// on the chequered flag). On the Lock Screen the car rides on the line at the point the timer has reached.
private struct SectorBars: View {
    let state: FocusTimerAttributes.ContentState
    let height: CGFloat
    var showsCar = false
    var tyre: Color = .white
    @Environment(\.isLuminanceReduced) private var dimmed

    private let colors = [Paint.sectorRed, Paint.sectorBlue, Paint.sectorYellow]
    private let carWidth: CGFloat = 60
    private static let spacing: CGFloat = 8
    private static let iconWidth: CGFloat = 24
    /// Room before the first bar, where the car stands at the start
    private var carRoom: CGFloat { showsCar ? 26 : 0 }

    /// How far through the timer it is as this view is drawn: from the clock while it runs, as it stood while paused.
    private var progress: Double {
        if state.isPaused { return min(1, max(0, state.lapProgress)) }
        let total = max(1, state.endTime.timeIntervalSince(state.startTime))
        return min(1, max(0, Date.now.timeIntervalSince(state.startTime) / total))
    }

    /// The car's centre: sector by sector, then along that sector's bar.
    private func carCentre(in width: CGFloat) -> CGFloat {
        let segment = (width - carRoom - 2 * Self.spacing) / 3
        let bar = max(1, segment - Self.iconWidth - Self.spacing)
        let p = progress * 3
        let sector = min(2, Int(p))
        let fraction = min(1, max(0, p - Double(sector)))
        return carRoom + CGFloat(sector) * (segment + Self.spacing) + bar * CGFloat(fraction)
    }

    var body: some View {
        HStack(spacing: Self.spacing) {
            ForEach(0..<3, id: \.self) { index in
                HStack(spacing: Self.spacing) {
                    bar(index)
                    if index == 2 { FinishFlag(size: Self.iconWidth) } else { CoinMark(size: Self.iconWidth) }
                }
            }
        }
        .padding(.leading, carRoom)
        // The car sits on the line (centred on it), where the timer has reached
        .overlay(alignment: .leading) {
            if showsCar {
                GeometryReader { geo in
                    // The same car as on the timer screen's track
                    F1CarView(ring: tyre, running: !state.isPaused, width: carWidth)
                        .position(x: carCentre(in: geo.size.width), y: geo.size.height / 2)
                        .animation(dimmed ? nil : .linear(duration: 2), value: progress)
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
private struct CoinMark: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(Color(red: 255/255, green: 197/255, blue: 89/255))
            Circle().fill(Color(red: 176/255, green: 119/255, blue: 13/255)).padding(size * 0.09)
            Text("$")
                .font(.system(size: size * 0.5, weight: .bold))
                .foregroundStyle(Color(red: 255/255, green: 214/255, blue: 130/255))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The chequered flag that ends the last sector.
private struct FinishFlag: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "flag.checkered")
            .font(.system(size: size * 0.8, weight: .semibold))
            .foregroundStyle(.white)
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
