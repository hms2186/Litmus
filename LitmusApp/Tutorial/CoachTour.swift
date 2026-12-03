//
//  CoachTour.swift
//  The first-run tour, as a demo the learner takes part in. The screen dims except for the part a step is about,
//  and that part works: tapping it does what it always does. A short card (with the engineer peeking round it on some
//  steps) says what to try. While the learner is trying a feature the card shrinks to a guide bar that says what to do
//  next, follows what they do, and offers Next once they have done it. Until then only the thing to use stays bright and
//  usable. Where the try fills the screen, and once it is done, nothing is dimmed. The bar can be dragged
//  out of the way. Every step starts afresh each time it is reached, forwards or backwards. Nothing studied during the tour is saved (see MainTabView).
//  Shown once after setup, and again from Settings, "Take the tour".
//

import SwiftUI
import Combine

/// The parts of the app the tour can highlight.
enum CoachTarget: Hashable {
    case chapters, timerCard, explainModes, explainMic, explainPrompt, decks, dailyGoal
}

/// Something the learner did that the tour follows.
enum CoachEvent: Hashable {
    case chapterOpened, chapterClosed, topicPicked
    case timerStarted, timerSkipped
    case explainSpeaking, explainSketching, explainTyping, explainChecking, explainChecked
    case deckOpened
}

/// What the guide bar says while a step is being tried. `done` means the learner has tried it, and Next is offered.
struct CoachGuide {
    let text: String
    var done = false
    /// The bar steps aside while a sheet covers it; the sheet says what to do itself
    var hidesBar = false
    /// What stays bright while this message is showing; nothing means the whole screen is in use
    var focus: [CoachTarget] = []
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
    /// The first thing the guide bar asks for. A step with one is tried before it is passed (its card says "Try It").
    var guide: String? = nil
    /// What stays bright and usable when the try starts: only what the first message asks for
    var focus: [CoachTarget] = []
    /// How the guide bar follows what the learner does
    var follow: [CoachEvent: CoachGuide] = [:]
    /// Doing this has already moved the app on to the next step's screen, so the tour moves with it
    var advances: CoachEvent? = nil
    /// Once the step has been done right, the tour moves on by itself this many seconds after the event (long enough to see
    /// the result); Next in the bar goes at once
    var autoNext: [CoachEvent: Double] = [:]
}

enum CoachScript {
    /// An iPhone cannot take Apple Pencil, so its Explain step offers Speak and Type only (the mic and the keyboard in the dock)
    private static var explainStep: CoachStep {
        if UIDevice.current.userInterfaceIdiom == .phone {
            // The whole dock is lit (the microphone and the keyboard button in it), since either one is a way to answer
            return CoachStep(tab: .explain, target: .explainMic, title: "3. Explain it",
                  text: "Say it or type it: tap the microphone to speak, or the keyboard to type. The engineer shows what was missing. Hints cost \(StudyProgressManager.hintCost) coins, free in this tour.",
                  action: "Try it: speak or type.",
                  guide: "Tap the microphone to speak, or the keyboard to type.",
                  focus: [.explainMic, .explainPrompt],
                  follow: [.explainSpeaking: CoachGuide(text: "Explain the topic in your own words, then tap Tap to finish."),
                           .explainTyping: CoachGuide(text: "Type a sentence or two in your own words, then tap Done at the top."),
                           .explainChecking: CoachGuide(text: "Checking your answer…"),
                           .explainChecked: CoachGuide(text: "Your answer is checked. Read the feedback, then tap Next.", done: true)])
        }
        return CoachStep(tab: .explain, target: .explainModes, title: "3. Explain it",
                  text: "Say it, sketch it or type it. In Sketch, the + button adds text and shapes for a diagram. The engineer shows what was missing. Hints cost \(StudyProgressManager.hintCost) coins, free in this tour.",
                  action: "Try it: speak, sketch or type.",
                  guide: "Choose Sketch or Type, or tap the big microphone to speak.",
                  focus: [.explainModes, .explainMic, .explainPrompt],
                  follow: [.explainSpeaking: CoachGuide(text: "Explain the topic in your own words, then tap Tap to finish."),
                           .explainSketching: CoachGuide(text: "Draw, write or add text with +, then tap Done."),
                           .explainTyping: CoachGuide(text: "Type a sentence or two in your own words, then tap Done."),
                           .explainChecking: CoachGuide(text: "Checking your answer…"),
                           .explainChecked: CoachGuide(text: "Your answer is checked. Read the feedback, then tap Next.", done: true)])
    }

    static let steps: [CoachStep] = [
        CoachStep(tab: .home, character: .side, title: "Welcome to Litmus",
                  text: "Study a topic, explain it back in your own words, and revise it. Try each step as you go: nothing you study during the tour is saved."),
        CoachStep(tab: .home, target: .chapters, character: .down, title: "1. Pick a chapter",
                  text: "Swipe through your chapters and tap one, then choose the topic you want to study today.",
                  action: "Try it: tap a chapter, then a topic.",
                  guide: "Tap any chapter card. Swipe sideways to see more.",
                  focus: [.chapters],
                  follow: [.chapterOpened: CoachGuide(text: "Now tap one topic in the list.", hidesBar: true),
                           .chapterClosed: CoachGuide(text: "Tap any chapter card. Swipe sideways to see more.", focus: [.chapters]),
                           .topicPicked: CoachGuide(text: "Topic chosen. Tap Next to set the timer.", done: true)]),
        CoachStep(tab: .timer, target: .timerCard, character: .watch, title: "2. Set a timer",
                  text: "Pick a focus time, then begin and study without distractions. Each session earns up to 3 coins.",
                  action: "Try it: pick a time, then tap Begin.",
                  guide: "Tap a focus time, then tap Begin.",
                  focus: [.timerCard],
                  follow: [.timerStarted: CoachGuide(text: "The lights go out, then your focus timer runs. Tap Next to go on.", done: true)],
                  advances: .timerSkipped),
        explainStep,
        CoachStep(tab: .flashcards, target: .decks, title: "4. Revise",
                  text: "Every chapter has a flashcard deck. The gold words are key terms: use them when you explain.",
                  action: "Try it: open a deck.",
                  guide: "Tap any chapter to open its deck.",
                  focus: [.decks],
                  follow: [.deckOpened: CoachGuide(text: "Swipe through a few cards, then tap Next.", done: true)]),
        CoachStep(tab: .home, target: .dailyGoal, character: .down, title: "5. Fill your daily goal",
                  text: "Your study time fills this bar. Fill it and today earns a flame in Weekly Streaks, further down. Tap a day there to see its goal and topics."),
        CoachStep(tab: .home, title: "You are ready",
                  text: "Fill your goal each day to keep your streak. Change the goal or set reminders in Settings, where you can also replay this tour."),
    ]
}

/// The full-screen overlay that runs the steps.
struct CoachTourView: View {
    /// Observed here and nowhere higher, so a view that moves redraws only the tour, never the app under it
    @ObservedObject private var store = CoachFrameStore.shared
    var onStep: (AppNavigationTab) -> Void
    /// The app hides its tab bar while a step is being tried, so the learner cannot wander off the tour
    var onTrying: (Bool) -> Void = { _ in }
    var onFinish: () -> Void

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.appReduceMotion) private var reduceMotion
    @Environment(\.appTextScale) private var textScale
    @State private var index = 0
    /// The learner has the whole screen, and the card is a small bar
    @State private var trying = false
    /// True for a moment after Start Over, while the screen is put back and the highlighted parts settle
    @State private var settling = false
    @State private var settleTask: Task<Void, Never>?
    /// What the guide bar says now, once the learner has done something in the step being tried
    @State private var guide: CoachGuide?
    /// Where the small bar has been dragged to
    @State private var barOffset = CGSize.zero
    @GestureState private var barDrag = CGSize.zero
    /// The measured height of the card, used to keep it clear of the spotlight and to size the character
    @State private var calloutHeight: CGFloat = 200
    /// The guide bar's height, which grows with the text
    @State private var barMeasured: CGFloat = 64
    /// False for the first frames: the card is placed before anything is allowed to animate, so it opens where it belongs
    @State private var appeared = false
    /// The pending move on to the next step after a step has been done right
    @State private var autoNextTask: Task<Void, Never>?

    /// Every move in the tour: quick, and settling without a bounce
    private var motion: Animation { .smooth(duration: 0.3) }
    /// The same, or nothing with Reduce Motion
    private var stateMotion: Animation? { reduceMotion ? nil : motion }

    private var step: CoachStep { CoachScript.steps[index] }
    private var isLast: Bool { index == CoachScript.steps.count - 1 }

    /// Layout units per point: the app can be laid out larger than the screen, so fixed distances are scaled to match.
    private func unit(_ size: CGSize) -> CGFloat { max(1, size.width / UIScreen.main.bounds.width) }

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
            let local = store.frames.mapValues { f in CGRect(x: f.minX * k, y: f.minY * k, width: f.width * k, height: f.height * k) }
            let rect = spotlightRect(frames: local)
            ZStack {
                if trying {
                    // Right after Start Over the screen is put back and the highlighted parts move, so the highlight waits
                    // for them to settle and then fades in on the final spot instead of jumping about
                    focusLayer(settling ? [] : focusRects(frames: local, in: size))
                    tryingBar(size: size, top: top)
                } else {
                    dim(rect: rect)
                        .animation(reduceMotion || !appeared ? nil : motion, value: rect)
                        .allowsHitTesting(false)
                    blockers(around: rect, in: size)
                    callout(size: size, rect: rect, top: top)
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
            else if let next = step.follow[event] {
                // Doing it straight from the highlighted part starts the try as well
                if !trying { startTrying() }
                // Once the step has been tried, a later "not yet" message does not take Next away again
                if next.done || guide?.done != true { withAnimation(stateMotion) { guide = next } }
                // A step can move on by itself after an event (none does now: every step waits for Next)
                if let delay = step.autoNext[event] {
                    autoNextTask?.cancel()
                    let current = index
                    autoNextTask = Task { @MainActor in
                        try? await Task.sleep(for: .seconds(delay))
                        guard !Task.isCancelled, index == current else { return }
                        go(to: current + 1)
                    }
                }
            }
        }
        .onChange(of: trying) { _, on in onTrying(on) }
    }

    private func startTrying() {
        guide = nil
        barOffset = .zero
        withAnimation(stateMotion) { trying = true }
    }

    /// Start Over in the guide bar: the screen as it was before the try, and the try itself again from its first message
    /// (not the step's card: the learner has read it and asked only to do the action once more)
    private func restartStep() {
        autoNextTask?.cancel()
        settling = true
        onStep(step.tab)
        withAnimation(stateMotion) {
            trying = true
            guide = nil
            barOffset = .zero
        }
        settleTask?.cancel()
        settleTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled else { return }
            withAnimation(stateMotion) { settling = false }
        }
    }

    private func go(to next: Int) {
        guard CoachScript.steps.indices.contains(next) else { return }
        autoNextTask?.cancel()
        settleTask?.cancel()
        settling = false
        withAnimation(stateMotion) {
            trying = false
            guide = nil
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

    // MARK: Focus while trying

    /// What stays bright during a try. It is all or nothing: if any part the learner needs cannot be found on screen,
    /// nothing is dimmed, so the tour can never shut them out of the thing it is asking for.
    private func focusRects(frames: [CoachTarget: CGRect], in size: CGSize) -> [(target: CoachTarget, rect: CGRect)] {
        let wanted = guide?.focus ?? step.focus
        let screen = CGRect(origin: .zero, size: size)
        let found = wanted.compactMap { target -> (target: CoachTarget, rect: CGRect)? in
            let r = rect(for: target, in: frames)
            let seen = r.intersection(screen)
            return r != .zero && !seen.isNull && seen.width * seen.height > r.width * r.height * 0.4 ? (target, r) : nil
        }
        return found.count == wanted.count ? found : []
    }

    /// Dims and blocks everything but the holes, and outlines them in the guide bar's yellow so the eye goes there.
    private func focusLayer(_ lit: [(target: CoachTarget, rect: CGRect)]) -> some View {
        // Even-odd filling would turn a target that sits inside another (the keyboard button inside the iPhone's mic dock)
        // back into dimmed, blocked screen, so a target inside another is left to the bigger one's hole
        let all = lit.map(\.rect)
        let holes = all.enumerated().filter { i, r in
            !all.enumerated().contains { j, other in j != i && other.insetBy(dx: -0.5, dy: -0.5).contains(r) && (other != r || j < i) }
        }.map(\.element)
        // Something to read is left bright without an outline: the outline means "use this"
        let ringed = lit.filter { $0.target != .explainPrompt }.map(\.rect)
        return ZStack {
            if !holes.isEmpty {
                Group {
                    Color.black.opacity(0.62)
                        .mask { FocusHoles(holes: holes).fill(style: FillStyle(eoFill: true)) }
                        .allowsHitTesting(false)
                    // Touches outside the holes stop here; inside them they reach the app
                    Color.clear
                        .contentShape(FocusHoles(holes: holes), eoFill: true)
                        .onTapGesture {}
                        .gesture(DragGesture(minimumDistance: 8))
                    ForEach(ringed.indices, id: \.self) { i in
                        focusRing(ringed[i])
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(stateMotion, value: holes.isEmpty)
        .accessibilityHidden(true)
    }

    private func focusRing(_ rect: CGRect) -> some View {
        let ring = RoundedRectangle(cornerRadius: 28, style: .continuous)
            .stroke(AppTheme.typographyYellow, lineWidth: 3)
        return Group {
            if reduceMotion {
                ring
            } else {
                // A slow breath, enough to catch the eye without flashing
                ring.phaseAnimator([1.0, 0.4]) { view, strength in view.opacity(strength) } animation: { _ in .easeInOut(duration: 0.9) }
            }
        }
        .frame(width: rect.width, height: rect.height)
        .position(x: rect.midX, y: rect.midY)
        .allowsHitTesting(false)
    }

    // MARK: The guide bar shown while the learner tries a feature

    /// One height for every message, so the bar never changes size or moves as the guide follows along
    private static let barBaseHeight: CGFloat = 64
    /// The system's top row (back button, tab bar) starts this far under the safe area
    private static let topRowInset: CGFloat = 10
    /// The room each side of the bar needs for the corner buttons when it shares their row
    private static let cornerRoom: CGFloat = 140

    private func tryingBar(size: CGSize, top: CGFloat) -> some View {
        // On a wide screen the bar sits in the top row, between the back button and the corner buttons, level with them. Where
        // it would cover them (a narrow or portrait window) it takes a row of its own underneath.
        let sharesTopRow = size.width >= 700 + 2 * Self.cornerRoom
        let barWidth = min(700, size.width - 32)
        let barTop = top + Self.topRowInset + (sharesTopRow ? 0 : 68)
        // With large text, or on a bar as narrow as a phone's, the message and the buttons cannot share one row (the message
        // would be cut off): the buttons go under it and the bar grows
        let largeText = textScale > 1.15
        let stacked = largeText || barWidth < 500
        // On a phone the step's name shares the buttons' row, so the bar stays low enough to clear what is under it
        let nameBesideButtons = stacked && !largeText
        // A dragged bar stays on the screen
        let limitX = max(0, (size.width - barWidth) / 2 - 8)
        let limitY = max(0, size.height - barTop - barMeasured - 24)
        func kept(_ offset: CGSize) -> CGSize {
            CGSize(width: min(max(offset.width, -limitX), limitX), height: min(max(offset.height, 0), limitY))
        }
        let position = kept(CGSize(width: barOffset.width + barDrag.width, height: barOffset.height + barDrag.height))
        let done = guide?.done == true
        let message = guide?.text ?? step.guide ?? ""
        let name = Text(step.title)
            .scaledFont(size: 12, weight: .semibold)
            .foregroundStyle(.white.opacity(0.75))
            .lineLimit(1)
        let words = HStack(spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : "hand.tap.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(done ? Color.green : AppTheme.typographyYellow)
                .contentTransition(.symbolEffect(.replace))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                if !nameBesideButtons { name }
                Text(message)
                    .scaledFont(size: 15, weight: .semibold)
                    .foregroundStyle(.white)
                    // Two lines are always kept under the buttons' row, so the bar keeps one height as the message changes
                    .lineLimit(largeText ? 10 : 2, reservesSpace: stacked && !largeText)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: stacked)
                    .contentTransition(.opacity)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        let buttons = HStack(spacing: 12) {
            Button("Start Over") { restartStep() }
                .tourButtonText()
                .litmusGlassButton()
            // Next is earned by trying the step. Until then the same place offers to skip it, so nobody is stuck
            if done {
                Button("Next") { next() }
                    .tourButtonText()
                    .litmusProminentGlassButton()
            } else {
                skipStepButton
            }
            endButton
        }
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .trailing, spacing: largeText ? 12 : 8)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            words
            if nameBesideButtons {
                HStack(spacing: 12) {
                    name
                    Spacer(minLength: 0)
                    buttons
                }
            } else {
                buttons
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.vertical, stacked ? (largeText ? 14 : 10) : 0)
        .controlSize(.regular)
        .frame(width: barWidth)
        .frame(minHeight: Self.barBaseHeight)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height.rounded(.up) } action: { barMeasured = $0 }
        // The same Liquid Glass surface and edge as the tour's card
        .litmusGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 0.75))
        .onChange(of: message) { _, text in AccessibilityNotification.Announcement(text).post() }
        .offset(position)
        .gesture(
            DragGesture()
                .updating($barDrag) { value, state, _ in state = value.translation }
                .onEnded { value in
                    barOffset = kept(CGSize(width: barOffset.width + value.translation.width, height: barOffset.height + value.translation.height))
                }
        )
        .padding(.top, barTop)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .opacity(guide?.hidesBar == true ? 0 : 1)
        .allowsHitTesting(guide?.hidesBar != true)
        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
    }

    // MARK: Card

    private func callout(size: CGSize, rect: CGRect, top: CGFloat) -> some View {
        let wide = sizeClass != .compact
        let character = step.character
        // Never taller than the box
        let characterHeight = min(wide ? 190 : 128, calloutHeight - 20)
        let characterWidth = character.map { characterHeight * $0.aspect } ?? 0
        let edge = character.map { characterWidth * $0.edge } ?? 0     // what stands left of the card
        let reach = characterWidth - edge                              // his fingers, over the card
        // The card stays centred, so a phone leaves the same room on both sides of it for him to stand in
        let widest = size.width - (character == nil ? 32 : 2 * (edge + 8))
        // Larger text gets a wider card, so it does not grow tall enough to cover what it is about
        // On a phone the card takes all the width the engineer leaves (16 points of margin each side), so it sits against the
        // right margin with him standing in the room on its left; centred, it would be as narrow as that room is on both sides
        let phoneCard = !wide && character != nil
        let cardWidth = max(0, min(wide ? 420 * min(max(textScale, 1), 1.35) : (phoneCard ? size.width - 32 - edge : widest), widest + (phoneCard ? 2 * (edge + 8) : 0)))
        let centreX = phoneCard ? size.width - 16 - cardWidth / 2 : size.width / 2
        let centre = CGPoint(x: centreX, y: cardY(size: size, rect: rect, top: top))
        return card(leadingRoom: reach)
            .frame(width: cardWidth)
            .fixedSize(horizontal: false, vertical: true)
            .litmusGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 0.75))
            // A card with nothing to use behind it keeps VoiceOver on itself. One with a highlighted part leaves it reachable
            .accessibilityAddTraits(step.target == nil ? .isModal : [])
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

    /// The name, the text and what to try, then Back on the left, and a skip and one button forward on the right.
    private func card(leadingRoom: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Text(step.title)
                    .scaledFont(size: 21, weight: .bold)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                // Ends the whole tour. The welcome card says it in words ("Skip tour"), and the last card finishes it
                if index > 0 && !isLast { endButton }
            }
            // The cross is a little taller than the title; it must not push the text further down
            .padding(.vertical, index > 0 && !isLast ? -4 : 0)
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
            // One row where it fits; at large text sizes, one button to a line with the main one first
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    backButton
                    Spacer(minLength: 0)
                    skipButton
                    primaryButton
                }
                VStack(alignment: .trailing, spacing: 12) {
                    primaryButton
                    skipButton
                    backButton
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .controlSize(.regular)
        .padding(.vertical, 16)
        .padding(.trailing, 16)
        .padding(.leading, 16 + leadingRoom)
    }

    /// The first card has nothing before it
    @ViewBuilder private var backButton: some View {
        if index > 0 {
            // A chevron on a phone, where Back, Skip Step and the main button do not fit on one line with words
            if sizeClass == .compact && textScale <= 1.15 {
                Button("Back", systemImage: "chevron.left") { go(to: index - 1) }
                    .labelStyle(.iconOnly)
                    .tourButtonText()
                    .litmusGlassButton()
                    .buttonBorderShape(.circle)
            } else {
                Button("Back") { go(to: index - 1) }
                    .tourButtonText()
                    .litmusGlassButton()
            }
        }
    }

    /// Right beside the button that moves forward. On the welcome card it passes the whole tour; on a step to be tried it
    /// passes that step only. A step with nothing to try needs no skip: Next already does it
    @ViewBuilder private var skipButton: some View {
        if index == 0 {
            Button("Skip Tour") { finish() }
                .tourButtonText()
                .litmusGlassButton()
        } else if step.guide != nil {
            skipStepButton
        }
    }

    /// One button forward: a step that opens up the screen is tried first, and only then offers Next
    private var primaryButton: some View {
        let mustTry = step.guide != nil
        return Button(mustTry ? "Try It" : (isLast ? "Start Studying" : (index == 0 ? "Show Me" : "Next"))) {
            if mustTry { startTrying() } else { next() }
        }
        .tourButtonText()
        .litmusProminentGlassButton()
        // The likeliest choice is the default button: Return on a keyboard presses it
        .keyboardShortcut(.defaultAction)
    }

    /// Passes this step only: the next one opens from its start
    private var skipStepButton: some View {
        Button("Skip Step") { next() }
            .tourButtonText()
            .litmusGlassButton()
    }

    private var endButton: some View {
        Button("End the tour", systemImage: "xmark") { finish() }
            .labelStyle(.iconOnly)
            .tourButtonText()
            .litmusGlassButton()
            .buttonBorderShape(.circle)
    }

    private func next() {
        if isLast { finish() } else { go(to: index + 1) }
    }

    /// Below the highlighted part when it fits there, else above it; dead centre when nothing is highlighted. A part too
    /// big for either keeps its highlight, and the card goes to the top, over its heading rather than its controls.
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
        step.target.map { rect(for: $0, in: frames) } ?? .zero
    }

    private func rect(for target: CoachTarget, in frames: [CoachTarget: CGRect]) -> CGRect {
        guard let frame = frames[target], frame.width > 0 else { return .zero }
        return frame.insetBy(dx: -8, dy: -8)
    }

    private func finish() {
        onFinish()
    }
}

private extension View {
    /// The tour's button lettering: it follows the text size and never wraps or truncates
    func tourButtonText() -> some View {
        scaledFont(size: 15, weight: .semibold).lineLimit(1).fixedSize()
    }
}

/// The whole screen with rounded holes in it. Filled, or hit-tested, with the even-odd rule the holes stay open.
private struct FocusHoles: Shape {
    let holes: [CGRect]
    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        for hole in holes {
            path.addRoundedRect(in: hole, cornerSize: CGSize(width: 28, height: 28), style: .continuous)
        }
        return path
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
