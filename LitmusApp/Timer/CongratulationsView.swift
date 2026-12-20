//
//  CongratulationsView.swift
//  Shown when the focus lap ends (the timer reaches zero or the student taps Finish).
//  Layout follows the Figma "Congratulations" frame: a dark card with the headline and subtitle on
//  top, the confetti character bottom-left, the question and two actions on the right, and the
//  privacy disclaimer along the bottom.
//

import SwiftUI

public struct CongratulationsView: View {
    public var driverName: String
    /// The topic the student chose for this session; the question names it.
    public var topicTitle: String
    public var onMoreTime: () -> Void
    public var onStartRadio: () -> Void
    /// On an iPhone it is the system's sheet, like first-time setup: a column that reads top to bottom
    public var asSheet: Bool
    /// The timer ran without a topic: the two choices are Home and Choose Topic
    var needsTopic: Bool
    var grade: String
    /// A topic was picked here, after the timer
    var onTopicChosen: (NCERTTopic) -> Void
    @State private var choosingTopic = false
    @State private var picked: NCERTTopic?

    private let headlineColor = AppTheme.focusGold
    @State private var appeared = false
    @Environment(\.appReduceMotion) private var reduceMotion

    init(
        driverName: String = "Aarushi",
        topicTitle: String = "",
        onMoreTime: @escaping () -> Void,
        onStartRadio: @escaping () -> Void,
        asSheet: Bool = false,
        needsTopic: Bool = false,
        grade: String = "Class 10",
        onTopicChosen: @escaping (NCERTTopic) -> Void = { _ in }
    ) {
        self.needsTopic = needsTopic
        self.grade = grade
        self.onTopicChosen = onTopicChosen
        self.asSheet = asSheet
        self.driverName = driverName
        self.topicTitle = topicTitle
        self.onMoreTime = onMoreTime
        self.onStartRadio = onStartRadio
    }

    public var body: some View {
        Group {
            if asSheet { sheetBody } else { cardBody }
        }
        // The topic is handed on once the sheet has gone, so the two never close over each other
        .sheet(isPresented: $choosingTopic, onDismiss: { if let picked { onTopicChosen(picked) } }) {
            TopicChooserSheet(grade: grade,
                              onChoose: { picked = $0; choosingTopic = false },
                              onClose: { choosingTopic = false })
                .presentationSizing(.page)
                .presentationCornerRadius(36)
        }
    }

    private var secondaryTitle: String { needsTopic ? "Home" : "Not Yet" }
    private var primaryTitle: String { needsTopic ? "Choose Topic" : "Start" }
    private func primaryAction() {
        if needsTopic { choosingTopic = true } else { onStartRadio() }
    }

    /// The sheet: the popper on top, the congratulation and the question under it, the two choices at the foot, all
    /// centred in one column (HIG, Sheets: one clear task, the main action first and as wide as the content).
    private var sheetBody: some View {
        VStack(spacing: 0) {
            // One centred column: the congratulation, what to do next, and the chapter on its own line, large enough to
            // read at arm's length
            VStack(spacing: 14) {
                Text("Congratulations")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundStyle(headlineColor)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text(driverName.isEmpty ? "Driver" : driverName)
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(headlineColor)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                VStack(spacing: 6) {
                    Text(needsTopic ? "Now choose what you studied" : "It’s time to explain")
                        .font(.title2)
                        .foregroundStyle(.white.opacity(0.75))
                    Text(needsTopic ? "Then explain it" : topicName)
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.7)
                        .lineLimit(3)
                }
                .padding(.top, 8)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 52)
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : 14)

            // The popper stands above the choices, so it is seen whole: the picture is cut off at the waist, and the
            // choices sit directly under that edge
            Image("congratulations_character")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 12)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .offset(y: appeared || reduceMotion ? 0 : 60)
                .opacity(appeared ? 1 : 0)
                .accessibilityHidden(true)

            // Side by side (HIG, Buttons): the main action on the trailing side, as in an alert
            HStack(spacing: 12) {
                Button(action: onMoreTime) {
                    Text(secondaryTitle)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                }
                .litmusGlassButton()
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .tint(.white)
                .accessibilityLabel(needsTopic ? "Go to Home" : "Not yet, I want more time")
                Button(action: primaryAction) {
                    Text(primaryTitle)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                }
                .litmusProminentGlassButton()
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .tint(AppTheme.accent)
                .accessibilityLabel(needsTopic ? "Choose a topic to explain" : "Yes, start explaining")
            }
            .padding(.top, 12)
            .opacity(appeared ? 1 : 0)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The system sheet's own black, not the app's red backdrop
        .presentationBackground(.black)
        .overlay {
            if !reduceMotion {
                ConfettiBurst(origin: UnitPoint(x: 0.6, y: 0.55))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .interactiveDismissDisabled()
        .presentationDragIndicator(.hidden)
        .accessibilityElement(children: .contain)
        .onAppear {
            withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.7)) { appeared = true }
        }
    }

    private var cardBody: some View {
        ZStack {
            AppBackground()

            card
                .padding(.horizontal, 58)
                .padding(.vertical, 56)
        }
        .accessibilityElement(children: .contain)
        .onAppear {
            withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.8)) { appeared = true }
        }
    }

    /// The chapter or topic named under "It's time to explain", or the general words when none was chosen.
    private var topicName: String {
        let topic = topicTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return topic.isEmpty ? "what you learned" : topic
    }

    /// "It's time to explain <topic>", or the general line when no topic was chosen.
    private var question: String {
        if needsTopic { return "Choose what you studied, then explain it" }
        let topic = topicTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return topic.isEmpty ? "It’s time to explain what you learned" : "It’s time to explain \(topic)"
    }

    private var card: some View {
        ZStack {
            // Character: bottom-left, allowed to run to the card's edge
            HStack {
                VStack {
                    Spacer()
                    Image("congratulations_character")
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 520, maxHeight: 440, alignment: .bottomLeading)
                        .offset(x: appeared || reduceMotion ? 0 : -60)
                        .opacity(appeared ? 1 : 0)
                        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.7, dampingFraction: 0.78).delay(0.1), value: appeared)
                        .accessibilityHidden(true)
                }
                Spacer()
            }

            VStack(spacing: 10) {
                Text("Congratulations \(driverName.isEmpty ? "Driver" : driverName)")
                    .scaledFont(size: 52, weight: .semibold)
                    .foregroundStyle(headlineColor)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(question)
                    .scaledFont(size: 36, weight: .regular)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                    .lineLimit(2)
                Spacer()
            }
            .padding(.top, 96)
            .padding(.horizontal, 40)
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : -18)

            HStack {
                Spacer()
                VStack(spacing: 40) {
                    HStack(spacing: 24) {
                        Button(action: onMoreTime) {
                            Text(secondaryTitle)
                                .scaledFont(size: 18, weight: .medium)
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .padding(.horizontal, 12)
                                .frame(width: 150, height: 42)
                        }
                        .litmusGlassButton()
                        .buttonBorderShape(.capsule)
                        .accessibilityLabel(needsTopic ? "Go to Home" : "Not yet, I want more time")
                        Button(action: primaryAction) {
                            Text(primaryTitle)
                                .scaledFont(size: 18, weight: .medium)
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .padding(.horizontal, 12)
                                .frame(width: 150, height: 42)
                        }
                        .litmusProminentGlassButton()
                        .buttonBorderShape(.capsule)
                        .tint(AppTheme.accent)
                        .accessibilityLabel(needsTopic ? "Choose a topic to explain" : "Yes, start explaining")
                    }
                }
                .padding(.trailing, 60)
                .padding(.top, 150)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared || reduceMotion ? 0 : 18)
                .animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.8).delay(0.35), value: appeared)
            }
        }
        .overlay {
            if !reduceMotion {
                // The burst leaves the popper (about a third across, 70% down) and flies across the card
                ConfettiBurst(origin: UnitPoint(x: 0.34, y: 0.66))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 18/255, green: 18/255, blue: 20/255).opacity(0.94), in: RoundedRectangle(cornerRadius: 44, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 44, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 44, style: .continuous))
    }
}


/// Confetti that shoots out of a point and flies across the whole card: a big burst, then two smaller
/// ones. Each piece has its own direction, speed, spin and colour; drag slows it and gravity pulls it down.
struct ConfettiBurst: View {
    let origin: UnitPoint

    private struct Piece {
        let angle: Double, speed: Double, spin: Double, wobble: Double, phase: Double
        let size: CGSize, color: Color, delay: Double, ribbon: Bool
    }

    private let pieces: [Piece]
    private let start = Date()
    private static let lifetime = 4.2
    private static let lastBurstDelay = 3.2
    /// Set once every piece has faded, so the canvas stops redrawing.
    @State private var finished = false

    init(origin: UnitPoint) {
        self.origin = origin
        var generator = SeededGenerator(seed: 7)
        let colors: [Color] = [
            Color(red: 255/255, green: 24/255, blue: 36/255), .white, AppTheme.focusGold,
            Color(red: 10/255, green: 132/255, blue: 255/255), Color(red: 255/255, green: 120/255, blue: 24/255)
        ]
        pieces = (0..<150).map { index in
            let burst = index < 90 ? 0 : (index < 120 ? 1 : 2)
            return Piece(
                angle: Double.random(in: -2.7 ... -0.1, using: &generator),           // up, left and right
                speed: Double.random(in: 380...1250, using: &generator),
                spin: Double.random(in: -9...9, using: &generator),
                wobble: Double.random(in: 10...38, using: &generator),
                phase: Double.random(in: 0...6.28, using: &generator),
                size: CGSize(width: Double.random(in: 8...16, using: &generator), height: Double.random(in: 4...8, using: &generator)),
                color: colors.randomElement(using: &generator) ?? .white,
                delay: Double(burst) * 1.6,
                ribbon: Bool.random(using: &generator)
            )
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: finished)) { context in
            Canvas { canvas, size in
                let elapsed = context.date.timeIntervalSince(start)
                let ox = origin.x * size.width
                let oy = origin.y * size.height
                let drag = 1.5, gravity = 620.0
                for piece in pieces {
                    let t = elapsed - piece.delay
                    guard t > 0, t < Self.lifetime else { continue }
                    let decay = (1 - exp(-drag * t)) / drag
                    let x = ox + piece.speed * cos(piece.angle) * decay + sin(t * 5 + piece.phase) * piece.wobble * min(t, 1)
                    let y = oy + (piece.speed * sin(piece.angle) - gravity / drag) * decay + gravity / drag * t
                    let fade = t > Self.lifetime - 0.9 ? max(0, (Self.lifetime - t) / 0.9) : 1
                    var layer = canvas
                    layer.opacity = fade
                    layer.translateBy(x: x, y: y)
                    layer.rotate(by: .radians(piece.spin * t))
                    // Ribbons flip as they tumble
                    layer.scaleBy(x: 1, y: piece.ribbon ? CGFloat(cos(t * 6 + piece.phase)) : 1)
                    let rect = CGRect(x: -piece.size.width / 2, y: -piece.size.height / 2, width: piece.size.width, height: piece.size.height)
                    layer.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(piece.color))
                }
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(Self.lifetime + Self.lastBurstDelay + 0.5))
            finished = true
        }
    }
}

/// A repeatable random sequence, so the confetti looks the same every time.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 | 1 }
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}
