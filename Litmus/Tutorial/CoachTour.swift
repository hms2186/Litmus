//
//  CoachTour.swift
//  The first-run tour, as a demo the learner takes part in. The screen dims except for the part a step is about,
//  and that part works: tapping it does what it always does. A short card (with the engineer peeking round it on some
//  steps) says what to try. Once the learner is inside a feature, the dimming lifts and the card shrinks to a small
//  bar that can be dragged out of the way. Nothing studied during the tour is saved (see MainTabView).
//  Shown once after setup, and again from Settings, "Take the tour".
//

import SwiftUI
import Combine

/// The parts of the app the tour can highlight.
enum CoachTarget: Hashable {
    case streak, chapters, timerCard, explainModes, coins, decks, corner, avatar
}

/// Something the learner did that the tour follows.
enum CoachEvent {
    case topicPicked, timerStarted, timerSkipped, explainStarted, deckOpened, settingsOpened
}

/// Whether the tour's demo is on, and the way screens tell the tour what was done in them.
@MainActor
enum CoachDemo {
    static var isRunning = false
    static func send(_ event: CoachEvent) {
        guard isRunning else { return }
        NotificationCenter.default.post(name: .litmusCoachEvent, object: event)
    }
}

/// Frames of tagged views, in the screen's coordinate space, kept current as they move.
final class CoachFrameStore: ObservableObject {
    static let shared = CoachFrameStore()
    @Published var frames: [CoachTarget: CGRect] = [:]
}

/// Reports a view's frame to the tour, only while the view is the copy on screen.
private struct CoachTargetModifier: ViewModifier {
    let target: CoachTarget
    let active: Bool
    @State private var frame = CGRect.zero

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { new in
                frame = new
                report()
            }
            // A copy that comes on screen without moving still has to say where it is
            .onChange(of: active) { report() }
    }

    private func report() {
        guard active, frame != .zero else { return }
        // As with the card's height, a fraction of a point is not a move
        if let old = CoachFrameStore.shared.frames[target],
           abs(old.minX - frame.minX) < 1, abs(old.minY - frame.minY) < 1,
           abs(old.width - frame.width) < 1, abs(old.height - frame.height) < 1 { return }
        CoachFrameStore.shared.frames[target] = frame
    }
}

extension View {
    /// Lets the tour find this view. (Geometry is read live, so a frame is right even after a transition or scroll moved it.)
    /// Pass `active: false` on a hidden copy: two copies writing one target would keep overwriting each other for ever.
    func coachTarget(_ target: CoachTarget, active: Bool = true) -> some View {
        modifier(CoachTargetModifier(target: target, active: active))
    }
}

extension Notification.Name {
    /// Settings asks the app shell to run the tour again.
    static let litmusReplayTour = Notification.Name("litmusReplayTour")
    static let litmusCoachEvent = Notification.Name("litmusCoachEvent")
}

/// The engineer who peeks out from the middle of the card's left edge, no taller than the card. Each picture is cut flat
/// where he leans on a wall; that edge is laid on the card's edge, so his fingers curl over onto the card.
enum CoachCharacter: String {
    case side = "tour_character_side"   // points across, at the card
    case down = "tour_character_down"   // points down, at what is below
    case watch = "tour_character_watch" // taps a timer on the wrist

    /// The picture's width for each point of height
    var aspect: CGFloat {
        switch self {
        case .side: 661.0 / 1015.0
        case .down: 619.0 / 975.0
        case .watch: 662.0 / 1024.0
        }
    }
    /// How far across the picture the flat edge is (the rest is his fingers reaching past it)
    var edge: CGFloat {
        switch self {
        case .side: 0.868
        case .down: 0.914
        case .watch: 1          // cut flush: nothing reaches onto the card
        }
    }
}

struct CoachStep {
    let tab: AppNavigationTab
    /// The part of the screen that is highlighted and can be used; nil is a card in the middle
    var target: CoachTarget? = nil
    var character: CoachCharacter? = nil
    let title: String
    let text: String
    /// What to try, said under the text
    var action: String? = nil
    /// Doing this means the learner is inside the feature: the dimming lifts so they can use the whole screen
    var opensUp: CoachEvent? = nil
    /// Doing this finishes the step
    var advances: CoachEvent? = nil
    /// The card also offers the whole screen, for a feature whose controls are spread across it
    var offersTry = false
}

enum CoachScript {
    static let steps: [CoachStep] = [
        CoachStep(tab: .home, character: .side, title: "Welcome to Litmus",
                  text: "Study a topic, explain it back in your own words, and revise it. Try each step as you go: nothing you study during the tour is saved."),
        CoachStep(tab: .home, target: .streak, character: .side, title: "Your streak",
                  text: "Study on a day and its flame lights up. Keep it going, and you earn streak freezes that save a missed day.",
                  action: "Try it: tap a day."),
        CoachStep(tab: .home, target: .chapters, character: .down, title: "1. Pick a chapter",
                  text: "Swipe through your chapters and tap one, then choose the topic you want to study today.",
                  action: "Try it: tap a chapter, then a topic.", advances: .topicPicked),
        CoachStep(tab: .timer, target: .coins, title: "Your coins",
                  text: "You start with \(StudyProgressManager.startingCoins) coins. A focus timer pays 1 coin at each third of the way, finishing included, so up to 3 a session. Spend \(StudyProgressManager.hintCost) coins in Explain to unlock hints for an answer. Hints are free during this tour."),
        CoachStep(tab: .timer, target: .timerCard, character: .watch, title: "2. Set a timer",
                  text: "Pick a focus time, from a quick stint to a deep session, then begin. The lights go out and you study without distractions.",
                  action: "Try it: pick a time, then tap Begin.", opensUp: .timerStarted, advances: .timerSkipped),
        CoachStep(tab: .explain, target: .explainModes, title: "3. Explain it",
                  text: "Tell it out loud or type it. The radio engineer checks your explanation, tells you what was missing, and gives hints.",
                  action: "Try it: speak, sketch or type.", opensUp: .explainStarted, offersTry: true),
        CoachStep(tab: .flashcards, target: .decks, title: "4. Revise",
                  text: "Every chapter has a flashcard deck. Flip through the ideas you need to look at again.",
                  action: "Try it: open a deck.", opensUp: .deckOpened),
        CoachStep(tab: .home, target: .corner, title: "Profile and Settings",
                  text: "Switch profiles here, and find your study calendar, daily goal and reminders in Settings.",
                  action: "Try it: open Settings.", opensUp: .settingsOpened),
        CoachStep(tab: .home, title: "You are ready",
                  text: "Pick a chapter and start your first session. You can replay this tour any time from Settings."),
    ]
}

/// The full-screen overlay that runs the steps.
struct CoachTourView: View {
    /// Observed here and nowhere higher, so a view that moves redraws only the tour, never the app under it
    @ObservedObject private var store = CoachFrameStore.shared
    var onStep: (AppNavigationTab) -> Void
    var onFinish: () -> Void

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.appReduceMotion) private var reduceMotion
    @State private var index = 0
    /// The learner has the whole screen, and the card is a small bar
    @State private var trying = false
    /// Where the small bar has been dragged to
    @State private var barOffset = CGSize.zero
    @GestureState private var barDrag = CGSize.zero
    /// The measured height of the card, used to keep it clear of the spotlight and to size the character
    @State private var calloutHeight: CGFloat = 200
    /// False for the first frames: the card is placed before anything is allowed to animate, so it opens where it belongs
    @State private var appeared = false

    /// Every move in the tour: quick, and settling without a bounce
    private var motion: Animation { .smooth(duration: 0.3) }

    private var step: CoachStep { CoachScript.steps[index] }
    private var isLast: Bool { index == CoachScript.steps.count - 1 }

    /// Layout units per point: the app can be laid out larger than the screen, so fixed distances are scaled to match.
    private func unit(_ size: CGSize) -> CGFloat { max(1, size.width / UIScreen.main.bounds.width) }

    /// The controls drawn in the top corner report either layout units or window units depending on when they are
    /// measured. Their height tells which: above this it is layout units (the buttons are 44 pt, the coin badge 48).
    private static let cornerHeights: [CoachTarget: CGFloat] = [.corner: 42, .avatar: 42, .coins: 45]

    private static var windowTopInset: CGFloat {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first(where: \.isKeyWindow)?.safeAreaInsets.top ?? 0
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            // The app is drawn in a design-sized space and scaled to the screen (see scaledToDevice), so window frames and
            // fixed distances are converted into that space
            let k = unit(size)
            let top = Self.windowTopInset * k
            // Everything inside the tab content reports window units
            let local = store.frames.reduce(into: [CoachTarget: CGRect]()) { result, entry in
                let f = entry.value
                let inLayoutUnits = Self.cornerHeights[entry.key].map { f.height > $0 } ?? false
                result[entry.key] = inLayoutUnits ? f : CGRect(x: f.minX * k, y: f.minY * k, width: f.width * k, height: f.height * k)
            }
            let wanted = spotlightRect(frames: local)
            // A part is highlighted in place only when the card fits above or below it without covering it
            let rect = fits(beside: wanted, in: size, top: top) ? wanted : .zero
            ZStack {
                if trying {
                    tryingBar(top: top)
                } else {
                    dim(rect: rect)
                        .animation(reduceMotion || !appeared ? nil : motion, value: rect)
                        .allowsHitTesting(false)
                    blockers(around: rect, in: size)
                    // When the part is too large to leave the card beside it, the card's button opens up the screen
                    callout(size: size, rect: rect, top: top, offersTry: step.offersTry || (step.action != nil && rect == .zero))
                }
            }
            .task {
                try? await Task.sleep(for: .milliseconds(80))
                appeared = true
            }
            .task(id: index) { onStep(step.tab) }
        }
        .ignoresSafeArea()
        .transition(.opacity)
        .onReceive(NotificationCenter.default.publisher(for: .litmusCoachEvent)) { note in
            guard let event = note.object as? CoachEvent else { return }
            if event == step.advances { go(to: index + 1) }
            else if event == step.opensUp { withAnimation(motion) { trying = true } }
        }
    }

    private func go(to next: Int) {
        guard CoachScript.steps.indices.contains(next) else { return }
        withAnimation(motion) {
            trying = false
            barOffset = .zero
            index = next
        }
    }

    // MARK: Dim with a hole

    private func dim(rect: CGRect) -> some View {
        Color.black.opacity(0.72)
            .mask {
                ZStack {
                    Rectangle()
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .blendMode(.destinationOut)
                }
                .compositingGroup()
            }
            .overlay {
                if rect != .zero {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(Color.white.opacity(0.75), lineWidth: 2)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                }
            }
    }

    /// Four clear panels round the highlighted part take every touch outside it; inside it, touches reach the app.
    private func blockers(around rect: CGRect, in size: CGSize) -> some View {
        let panels: [CGRect] = rect == .zero ? [CGRect(origin: .zero, size: size)] : [
            CGRect(x: 0, y: 0, width: size.width, height: max(0, rect.minY)),
            CGRect(x: 0, y: rect.maxY, width: size.width, height: max(0, size.height - rect.maxY)),
            CGRect(x: 0, y: rect.minY, width: max(0, rect.minX), height: rect.height),
            CGRect(x: rect.maxX, y: rect.minY, width: max(0, size.width - rect.maxX), height: rect.height),
        ]
        return ZStack {
            ForEach(panels.indices, id: \.self) { i in
                Color.clear
                    .contentShape(Rectangle())
                    .frame(width: panels[i].width, height: panels[i].height)
                    .onTapGesture {}
                    .gesture(DragGesture(minimumDistance: 8))
                    .position(x: panels[i].midX, y: panels[i].midY)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: The small bar shown while the learner tries a feature

    private func tryingBar(top: CGFloat) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.white.opacity(0.5))
                .accessibilityHidden(true)
            Text(step.title)
                .scaledFont(size: 15, weight: .semibold)
                .foregroundStyle(.white)
                .lineLimit(1)
            Button { go(to: index + 1) } label: {
                Text("Next").scaledFont(size: 15, weight: .semibold)
            }
            .litmusProminentGlassButton()
            .buttonBorderShape(.capsule)
            .tint(AppTheme.accent)
            Button { finish() } label: {
                Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).frame(width: 28, height: 28)
            }
            .foregroundStyle(.white.opacity(0.7))
            .accessibilityLabel("End the tour")
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .background(Color(white: 0.14).opacity(0.96), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.3), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 12, y: 5)
        .offset(x: barOffset.width + barDrag.width, y: barOffset.height + barDrag.height)
        .gesture(
            DragGesture()
                .updating($barDrag) { value, state, _ in state = value.translation }
                .onEnded { value in barOffset.width += value.translation.width; barOffset.height += value.translation.height }
        )
        // At the top, between the corner buttons: a feature's own controls are along the bottom
        .padding(.top, top + 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    // MARK: Card

    private func callout(size: CGSize, rect: CGRect, top: CGFloat, offersTry: Bool) -> some View {
        let wide = sizeClass != .compact
        let character = step.character
        // Never taller than the box
        let characterHeight = min(wide ? 190 : 156, calloutHeight - 20)
        let characterWidth = character.map { characterHeight * $0.aspect } ?? 0
        let edge = character.map { characterWidth * $0.edge } ?? 0     // what stands left of the card
        let reach = characterWidth - edge                              // his fingers, over the card
        // The card stays centred, so a phone leaves the same room on both sides of it for him to stand in
        let widest = size.width - (character == nil ? 32 : 2 * (edge + 8))
        let cardWidth = max(0, min(wide ? 420 : widest, widest))
        let centre = CGPoint(x: size.width / 2, y: cardY(size: size, rect: rect, top: top))
        return card(leadingRoom: reach, offersTry: offersTry)
            .frame(width: cardWidth)
            .fixedSize(horizontal: false, vertical: true)
            .litmusGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 0.75))
            // Changes of a point or less are ignored: pixel rounding makes the height differ by a fraction with the
            // card's position, and following that moves the card, which changes the height again, for ever
            .onGeometryChange(for: CGFloat.self) { $0.size.height.rounded(.up) } action: { height in
                if abs(height - calloutHeight) > 1 { calloutHeight = height }
            }
            // Out of the middle of the left edge
            .overlay(alignment: .leading) {
                if let character {
                    CoachCharacterView(character: character, height: characterHeight)
                        .id(character)          // a new picture pops out again
                        .offset(x: -edge)
                        .transition(.opacity)
                }
            }
            .scaleEffect(appeared || reduceMotion ? 1 : 0.94)
            .opacity(appeared ? 1 : 0)
            .position(centre)
            .animation(reduceMotion || !appeared ? nil : motion, value: centre)
            .animation(reduceMotion || !appeared ? nil : motion, value: index)
            .animation(reduceMotion ? nil : .smooth(duration: 0.22), value: appeared)
    }

    /// The name, the text and what to try, then Prev and Next.
    private func card(leadingRoom: CGFloat, offersTry: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(step.title)
                    .scaledFont(size: 21, weight: .bold)
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if !isLast {
                    Button("Skip") { finish() }
                        .scaledFont(size: 14, weight: .medium)
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(minWidth: 44, minHeight: 28)
                }
            }
            Text(step.text)
                .contentTransition(.opacity)
                .scaledFont(size: 16)
                .foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            if let action = step.action {
                Text(action)
                    .scaledFont(size: 15, weight: .semibold)
                    .foregroundStyle(AppTheme.typographyYellow)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                // The first step has nothing before it
                if index > 0 {
                    Button { go(to: index - 1) } label: { buttonText("Prev") }
                        .litmusGlassButton()
                        .buttonBorderShape(.capsule)
                        .tint(.white)
                        // Clear glass all but disappears on the dimmed screen: a faint fill keeps the button's shape
                        .background(Color.white.opacity(0.14), in: Capsule())
                }
                Spacer(minLength: 0)
                if offersTry {
                    Button { next() } label: { buttonText("Next") }
                        .litmusGlassButton()
                        .buttonBorderShape(.capsule)
                        .tint(.white)
                        .background(Color.white.opacity(0.14), in: Capsule())
                    Button { withAnimation(motion) { trying = true } } label: { buttonText("Try it") }
                        .litmusProminentGlassButton()
                        .buttonBorderShape(.capsule)
                        .tint(AppTheme.accent)
                } else {
                    Button { next() } label: { buttonText(isLast ? "Start studying" : (index == 0 ? "Show me" : "Next")) }
                        .litmusProminentGlassButton()
                        .buttonBorderShape(.capsule)
                        .tint(AppTheme.accent)
                }
            }
        }
        .padding(.vertical, 16)
        .padding(.trailing, 16)
        .padding(.leading, 16 + leadingRoom)
    }

    private func buttonText(_ title: String) -> some View {
        Text(title).scaledFont(size: 15, weight: .semibold).lineLimit(1).fixedSize()
    }

    private func next() {
        if isLast { finish() } else { go(to: index + 1) }
    }

    /// There is room for the card above or below the highlighted part.
    private func fits(beside rect: CGRect, in size: CGSize, top: CGFloat) -> Bool {
        guard rect != .zero else { return false }
        return size.height - rect.maxY - 36 >= calloutHeight || rect.minY - top - 28 >= calloutHeight
    }

    /// Below the highlighted part when it fits there, else above it; dead centre when nothing is highlighted.
    private func cardY(size: CGSize, rect: CGRect, top: CGFloat) -> CGFloat {
        if rect == .zero { return size.height * 0.5 }
        let half = calloutHeight / 2
        let roomBelow = size.height - rect.maxY - 36 >= calloutHeight
        let y = roomBelow ? rect.maxY + 20 + half : rect.minY - 20 - half
        return min(max(y, top + half + 8), size.height - half - 16)
    }

    // MARK: Positions

    /// The part of the screen kept bright and usable.
    private func spotlightRect(frames: [CoachTarget: CGRect]) -> CGRect {
        guard let target = step.target, var frame = frames[target], frame.width > 0 else { return .zero }
        // The profile picture sits beside Settings: one spotlight for both
        if target == .corner, let avatar = frames[.avatar], avatar.width > 0 { frame = frame.union(avatar) }
        return frame.insetBy(dx: -8, dy: -8)
    }

    private func finish() {
        onFinish()
    }
}

/// The engineer slides out from behind the middle of the card's edge, quickly and without wobbling.
private struct CoachCharacterView: View {
    let character: CoachCharacter
    let height: CGFloat
    @Environment(\.appReduceMotion) private var reduceMotion
    @State private var out = false

    var body: some View {
        // The flat edge is where he comes from, so it is the anchor of the movement
        let anchor = UnitPoint(x: character.edge, y: 0.5)
        Image(character.rawValue)
            .resizable()
            .scaledToFit()
            .frame(width: height * character.aspect, height: height)
            // The picture ends at his waist: it fades there instead of stopping on a straight line
            .mask {
                LinearGradient(stops: [.init(color: .white, location: 0), .init(color: .white, location: 0.86), .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .scaleEffect(out || reduceMotion ? 1 : 0.6, anchor: anchor)
            .offset(x: out || reduceMotion ? 0 : height * 0.16)
            .opacity(out ? 1 : 0)
            .onAppear {
                withAnimation(reduceMotion ? .easeIn(duration: 0.2) : .spring(response: 0.34, dampingFraction: 0.82).delay(0.08)) { out = true }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
