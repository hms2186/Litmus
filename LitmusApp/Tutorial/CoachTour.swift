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
import TipKit

/// The parts of the app the tour can highlight.
enum CoachTarget: Hashable {
    case chapters, timerCard, explainModes, explainMic, explainPrompt, decks, dailyGoal
}

/// Something the learner did that the tour follows.
enum CoachEvent: Hashable {
    case chapterOpened, chapterClosed, topicPicked
    case timerStarted, timerSkipped, timerCompleted, timerAborted
    case explainSpeaking, explainSketching, explainTyping, explainExitedMode, explainChecking, explainChecked, explainReviewClosed
    case deckOpened, deckClosed
    case enteredTab(AppNavigationTab)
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

/// The shape of a highlighted view, so the tour's cutout and focus ring hug its corners cleanly.
enum CoachShape: Equatable {
    case rounded(CGFloat)
    case capsule
}

/// A tagged view's frame and corner shape in the screen's coordinate space.
struct CoachTargetFrame: Equatable {
    let frame: CGRect
    let shape: CoachShape
}

/// Separate observable presentation state so frame updates do not rebuild hosts observing tour visibility.
final class CoachTourState: ObservableObject {
    static let shared = CoachTourState()
    @Published var isShowing = false
    /// True on Explain when Sketch, Type, or Debrief is open so `tryingBar` stays at the top clear of the keyboard.
    @Published var explainCanvasActive = false
}

/// Frames of tagged views, in the screen's coordinate space, kept current as they move.
final class CoachFrameStore: ObservableObject {
    static let shared = CoachFrameStore()
    @Published var entries: [CoachTarget: CoachTargetFrame] = [:]
}

/// Reports a view's frame to the tour, only while the view is the copy on screen.
private struct CoachTargetModifier: ViewModifier {
    let target: CoachTarget
    let shape: CoachShape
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
            .onChange(of: shape) { report() }
    }

    private func report() {
        guard active, frame != .zero else { return }
        // As with the card's height, a fraction of a point is not a move
        if let old = CoachFrameStore.shared.entries[target],
           old.shape == shape,
           abs(old.frame.minX - frame.minX) < 1, abs(old.frame.minY - frame.minY) < 1,
           abs(old.frame.width - frame.width) < 1, abs(old.frame.height - frame.height) < 1 { return }
        CoachFrameStore.shared.entries[target] = CoachTargetFrame(frame: frame, shape: shape)
    }
}

extension View {
    /// Lets the tour find this view and match the spotlight cutout to its corner shape.
    /// Pass `active: false` on a hidden copy: two copies writing one target would keep overwriting each other for ever.
    func coachTarget(_ target: CoachTarget, cornerRadius: CGFloat = 28, capsule: Bool = false, active: Bool = true) -> some View {
        modifier(CoachTargetModifier(target: target, shape: capsule ? .capsule : .rounded(cornerRadius), active: active))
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
    /// Doing any of these has already moved the app on to the next step's screen or completed the milestone
    var advances: Set<CoachEvent> = []
    /// Once the step has been done right, the tour moves on by itself this many seconds after the event (long enough to see
    /// the result); Next in the bar goes at once
    var autoNext: [CoachEvent: Double] = [:]
    /// TipKit tips that say what this step says. Once the tour has shown it, they are not shown again
    var teaches: [any Tip] = []
}

enum CoachScript {
    /// Two focused steps on Explain: Speak via the mic dock, and Sketch (iPad) or Type (iPhone) via the mode control.
    private static var explainSteps: [CoachStep] {
        let isPhone = UIDevice.current.userInterfaceIdiom == .phone
        let canSketch = DeviceKind.canSketch
        let speakFocus: [CoachTarget] = [.explainMic, .explainPrompt]
        let speakStep = CoachStep(
            tab: .explain,
            target: .explainMic,
            title: "3. Speak to explain",
            text: isPhone && !DeviceKind.isDuo
                ? "Tap the microphone and explain the topic out loud in your own words. Prefer typing? Use the keyboard button in the dock."
                : "Tap the microphone and explain the topic out loud in your own words. You can also sketch or type it from the Explain screen later.",
            action: nil,
            guide: "Tap the microphone to start speaking.",
            focus: speakFocus,
            follow: [
                .explainSpeaking: CoachGuide(text: canSketch ? "Speaking active! Next up: Sketch or Type…" : "Speaking active! Next up: Type…", done: true, focus: speakFocus),
                // Typing (or sketching on iPad) is the other way to explain; the step stays, the whole screen is theirs
                .explainTyping: CoachGuide(text: "Typing works too. Write a line or two, then tap Next.", done: true),
                .explainSketching: CoachGuide(text: "Sketching works too. Draw a little, then tap Next.", done: true),
                .explainExitedMode: CoachGuide(text: "Tap the microphone to start speaking.", focus: speakFocus),
                .explainChecking: CoachGuide(text: "Checking your explanation…"),
                .explainChecked: CoachGuide(text: canSketch ? "Done! Next up: Sketch or Type…" : "Done! Next up: Type…", done: true)
            ],
            advances: [.explainReviewClosed],
            autoNext: [.explainSpeaking: 1.5, .explainChecked: 1.5],
            teaches: [AnswerModeTip()]
        )

        return [speakStep]
    }

    static var steps: [CoachStep] {
        [
            CoachStep(tab: .home, character: .side, title: "Welcome to Litmus",
                      text: "Study a topic, explain it back in your own words, and revise it. A quick look around, about a minute. Nothing you do during the tour is saved."),
            CoachStep(tab: .home, target: .chapters, character: .down, title: "1. Pick a chapter",
                      text: "Swipe through your chapters and tap one, then choose the topic you want to study today.",
                      guide: "Tap any chapter card. Swipe sideways to see more.",
                      focus: [.chapters],
                      follow: [.chapterOpened: CoachGuide(text: "Now tap one topic in the list.", hidesBar: true),
                               .chapterClosed: CoachGuide(text: "Tap any chapter card. Swipe sideways to see more.", focus: [.chapters])],
                      advances: [.topicPicked]),
            CoachStep(tab: .timer, target: .timerCard, character: .watch, title: "2. Set a timer",
                      text: "Pick a focus time, then begin and study without distractions. Each session earns up to 3 coins.",
                      guide: "Tap a focus time, then tap Begin.",
                      focus: [.timerCard],
                      follow: [.timerStarted: CoachGuide(text: "Timer started. Tap Finish when you are ready (or wait for 0:00), then go on to Explain.", done: true),
                               .timerAborted: CoachGuide(text: "Tap a focus time, then tap Begin.", focus: [.timerCard])],
                      advances: [.timerSkipped, .timerCompleted]),
        ] + explainSteps + [
            CoachStep(tab: .flashcards, target: .decks, title: "4. Revise",
                      text: "Every chapter has a flashcard deck. The gold words are key terms: use them when you explain.",
                      guide: "Tap any chapter to open its deck.",
                      focus: [.decks],
                      follow: [.deckOpened: CoachGuide(text: "Swipe through a few cards, then go back or tap Next.", done: true)],
                      advances: [.deckClosed],
                      teaches: [KeyTermsTip()]),
            CoachStep(tab: .home, target: .dailyGoal, character: .down, title: "5. Fill your daily goal",
                      text: "Your study time fills this bar. Fill it and today earns a flame in Weekly Streaks, further down. Tap a day there to see its goal and topics.",
                      teaches: [HomeScrollTip()]),
            CoachStep(tab: .home, title: "You are ready",
                      text: "Fill your goal each day to keep your streak. Change the goal or set reminders in Settings, where you can also replay this tour."),
        ]
    }
}

/// The full-screen overlay that runs the steps.
struct CoachTourView: View {
    /// Observed here and nowhere higher, so a view that moves redraws only the tour, never the app under it
    @ObservedObject private var store = CoachFrameStore.shared
    @ObservedObject private var tourState = CoachTourState.shared
    var onStep: (AppNavigationTab) -> Void
    /// The app hides its tab bar while a step is being tried, so the learner cannot wander off the tour
    var onTrying: (Bool) -> Void = { _ in }
    var onFinish: () -> Void

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.appReduceMotion) private var reduceMotion
    @Environment(\.appTextScale) private var textScale
    @Environment(\.litmusScale) private var litmusScale
    @State private var index: Int = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-tourStep"), i + 1 < args.count, let step = Int(args[i + 1]), CoachScript.steps.indices.contains(step) {
            return step
        }
        #endif
        return 0
    }()
    /// The learner has the whole screen, and the card is a small bar
    @State private var trying: Bool = {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-tourTry")
        #else
        return false
        #endif
    }()
    /// True for a moment after Start Over, while the screen is put back and the highlighted parts settle
    @State private var settling = false
    @State private var settleTask: Task<Void, Never>?
    /// What the guide bar says now, once the learner has done something in the step being tried
    @State private var guide: CoachGuide?
    /// Where the small bar has been dragged to
    @State private var barOffset = CGSize.zero
    @GestureState private var barDrag = CGSize.zero
    /// The measured height of the card, cached per step so revisiting Next/Back never bounces vertically
    @State private var calloutHeight: CGFloat = 200
    @State private var calloutHeights: [Int: CGFloat] = [:]
    @State private var lastHole: CoachHole = .zero
    /// The guide bar's height, which grows with the text
    @State private var barMeasured: CGFloat = 64
    /// False for the first frames: the card is placed before anything is allowed to animate, so it opens where it belongs
    @State private var appeared = false
    /// The pending move on to the next step after a step has been done right
    @State private var autoNextTask: Task<Void, Never>?
    /// True when the app already navigated to the next step's tab, so `onStep` does not reset the newly entered screen
    @State private var suppressNextStepMove = false

    /// Every move in the tour: quick, and settling without a bounce
    private var motion: Animation { .smooth(duration: 0.3) }
    /// The same, or nothing with Reduce Motion
    private var stateMotion: Animation? { reduceMotion ? nil : motion }

    private var step: CoachStep { CoachScript.steps[index] }
    private var isLast: Bool { index == CoachScript.steps.count - 1 }

    /// Layout units per point: the app can be laid out larger than the screen, so fixed distances are scaled to match.
    /// Above 1 on the mini (drawn larger than the screen), below 1 on the 13-inch iPad (drawn smaller and magnified).
    private func unit(_ size: CGSize) -> CGFloat { 1 / max(litmusScale, 0.01) }

    private static var windowTopInset: CGFloat {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first(where: \.isKeyWindow)?.safeAreaInsets.top ?? 0
    }

    /// The strip an iPhone Duo keeps along one side for the clock, Wi-Fi and its bar; the card and guide bar stay out of it
    private static var duoSideInsets: (leading: CGFloat, trailing: CGFloat) {
        guard DeviceKind.isDuo, let insets = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows).first(where: \.isKeyWindow)?.safeAreaInsets else { return (0, 0) }
        return (insets.left, insets.right)
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            // The app is drawn in a design-sized space and scaled to the screen (see scaledToDevice), so window frames and
            // fixed distances are converted into that space
            let k = unit(size)
            let top = max(Self.windowTopInset, geo.safeAreaInsets.top) * k
            let bottom = geo.safeAreaInsets.bottom * k
            // Everything inside the tab content reports window units
            let local: [CoachTarget: CoachTargetFrame] = store.entries.mapValues { entry in
                let f = entry.frame
                let scaledFrame = CGRect(x: f.minX * k, y: f.minY * k, width: f.width * k, height: f.height * k)
                let scaledShape: CoachShape = switch entry.shape {
                case .capsule: .capsule
                case .rounded(let r): .rounded(r * k)
                }
                return CoachTargetFrame(frame: scaledFrame, shape: scaledShape)
            }
            let hole = spotlightHole(entries: local)
            let rect = hole.rect
            ZStack {
                if trying {
                    // Right after Start Over the screen is put back and the highlighted parts move, so the highlight waits
                    // for them to settle and then fades in on the final spot instead of jumping about
                    focusLayer(settling ? [] : focusHoles(entries: local, in: size))
                    tryingBar(size: size, top: top, entries: local)
                } else {
                    let animateHole = !reduceMotion && appeared && hole != .zero && lastHole != .zero
                    dim(hole: hole)
                        .animation(animateHole ? motion : nil, value: hole)
                        .allowsHitTesting(false)
                    blockers(around: rect, in: size)
                    callout(size: size, rect: rect, top: top, bottom: bottom, entries: local)
                }
            }
            .onChange(of: hole) { old, _ in lastHole = old }
            .task {
                await Task.yield()
                appeared = true
            }
            .task(id: index) {
                if suppressNextStepMove {
                    suppressNextStepMove = false
                    return
                }
                onStep(step.tab)
            }
        }
        .onChange(of: index, initial: true) { _, shown in
            for tip in CoachScript.steps[shown].teaches { tip.invalidate(reason: .actionPerformed) }
        }
        .ignoresSafeArea()
        .transition(.opacity)
        .onReceive(NotificationCenter.default.publisher(for: .litmusCoachEvent)) { note in
            guard let event = note.object as? CoachEvent else { return }
            if case .enteredTab(let tab) = event {
                guard tab != step.tab else { return }
                if let targetIndex = CoachScript.steps[index...].firstIndex(where: { $0.tab == tab })
                    ?? CoachScript.steps.firstIndex(where: { $0.tab == tab }) {
                    go(to: targetIndex, fromAppNavigation: true)
                }
                return
            }
            if step.advances.contains(event) {
                let fromNavigation = event == .topicPicked || event == .timerSkipped || event == .timerCompleted
                go(to: index + 1, fromAppNavigation: fromNavigation)
                return
            }
            // If Sketch or Type opens while still on the Speak step, switch directly into the Sketch/Type step so
            // neither the Speak banner nor the bottom mic spotlight stays orphaned over the Type/Sketch canvas.
            // Only when the next step really is on Explain: otherwise the next card (Revise, on Flashcards) would be
            // shown over the typing screen
            if step.tab == .explain, step.target == .explainMic,
               (event == .explainTyping || event == .explainSketching),
               CoachScript.steps.indices.contains(index + 1),
               CoachScript.steps[index + 1].tab == .explain {
                autoNextTask?.cancel()
                settleTask?.cancel()
                settling = false
                barOffset = .zero
                suppressNextStepMove = true
                index += 1
            }
            if event == .explainTyping || event == .explainSketching {
                tourState.explainCanvasActive = true
            }
            if let next = step.follow[event] {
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
        settleTask?.cancel()
        settling = true
        tourState.explainCanvasActive = false
        onStep(step.tab)
        withAnimation(stateMotion) {
            trying = true
            guide = nil
            barOffset = .zero
        }
        settleTask?.cancel()
        settleTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            withAnimation(stateMotion) { settling = false }
        }
    }

    private func go(to next: Int, fromAppNavigation: Bool = false) {
        guard CoachScript.steps.indices.contains(next) else { return }
        autoNextTask?.cancel()
        settleTask?.cancel()
        settling = false
        tourState.explainCanvasActive = false
        if fromAppNavigation { suppressNextStepMove = true }
        trying = false
        guide = nil
        barOffset = .zero
        index = next
    }

    // MARK: Dim with a hole

    private func dim(hole: CoachHole) -> some View {
        let rect = hole.rect
        let hasHole = rect.width > 0 && rect.height > 0
        return Color.black.opacity(0.72)
            .mask {
                ZStack {
                    Rectangle()
                    if hasHole {
                        RoundedRectangle(cornerRadius: hole.radius, style: .continuous)
                            .frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY)
                            .blendMode(.destinationOut)
                    }
                }
                .compositingGroup()
            }
            .overlay {
                if hasHole {
                    RoundedRectangle(cornerRadius: hole.radius, style: .continuous)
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
    private func focusHoles(entries: [CoachTarget: CoachTargetFrame], in size: CGSize) -> [(target: CoachTarget, hole: CoachHole)] {
        let wanted = guide?.focus ?? step.focus
        let screen = CGRect(origin: .zero, size: size)
        let found = wanted.compactMap { target -> (target: CoachTarget, hole: CoachHole)? in
            let h = hole(for: target, in: entries)
            let r = h.rect
            let seen = r.intersection(screen)
            return r != .zero && !seen.isNull && seen.width * seen.height > r.width * r.height * 0.4 ? (target, h) : nil
        }
        return found.count == wanted.count ? found : []
    }

    /// Dims and blocks everything but the holes, and outlines them in the guide bar's yellow so the eye goes there.
    private func focusLayer(_ lit: [(target: CoachTarget, hole: CoachHole)]) -> some View {
        // Even-odd filling would turn a target that sits inside another (the keyboard button inside the iPhone's mic dock)
        // back into dimmed, blocked screen, so a target inside another is left to the bigger one's hole
        let all = lit.map(\.hole)
        let holes = all.enumerated().filter { i, h in
            !all.enumerated().contains { j, other in j != i && other.rect.insetBy(dx: -0.5, dy: -0.5).contains(h.rect) && (other.rect != h.rect || j < i) }
        }.map(\.element)
        // Something to read is left bright without an outline: the outline means "use this"
        let ringed = lit.filter { $0.target != .explainPrompt }.map(\.hole)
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

    private func focusRing(_ hole: CoachHole) -> some View {
        let rect = hole.rect
        let ring = RoundedRectangle(cornerRadius: hole.radius, style: .continuous)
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

    private func tryingBar(size: CGSize, top: CGFloat, entries: [CoachTarget: CoachTargetFrame]) -> some View {
        // On a wide screen (including iPad portrait) the bar sits in the top row between the back button and corner controls;
        // on narrow screens it takes a row of its own underneath, or sits above the mic dock on Explain when radioCard is on top.
        let sides = Self.duoSideInsets
        let width = size.width - sides.leading - sides.trailing
        let cornerRoom = width >= 900 ? Self.cornerRoom : 155
        let sharesTopRow = width >= 760
        let barWidth = sharesTopRow ? min(700, width - 2 * cornerRoom) : min(700, width - 32)
        // Before iOS 26, on Flashcards the deck's expand and speaker buttons sit right under the bar, so it rides higher (still under
        // the back button's row). iOS 26 and later have their own top bar there and keep the usual place.
        // On the Timer tab a phone's topic title and coin pill sit under the top row, so the bar drops below them (further once the timer runs, when a long title wraps to two lines)
        let defaultBarTop = top + Self.topRowInset + (sharesTopRow ? 0 : (step.tab == .timer ? (guide?.done == true ? 140 : 118) : (step.tab == .flashcards && !LitmusTopControlsBar.isSupported ? 36 : 68)))
        let barTop: CGFloat = {
            if !sharesTopRow, step.tab == .explain, !tourState.explainCanvasActive, guide?.done != true,
               let micRect = entries[.explainMic]?.frame {
                return max(defaultBarTop, micRect.minY - barMeasured - 22)
            }
            return defaultBarTop
        }()
        // With large text, or on a bar as narrow as a phone's, the message and the buttons cannot share one row (the message
        // would be cut off): the buttons go under it and the bar grows
        let largeText = textScale > 1.15
        // (iPad portrait's bar is about 540 pt: beside the buttons the longer messages were cut off with "...")
        let stacked = largeText || barWidth < 620
        // On a phone the step's name shares the buttons' row, so the bar stays low enough to clear what is under it
        let nameBesideButtons = stacked && !largeText
        // A dragged bar stays on the screen
        let limitX = max(0, (width - barWidth) / 2 - 8)
        let minDragY = min(0, top + Self.topRowInset - barTop)
        let limitY = max(0, size.height - barTop - barMeasured - 24)
        func kept(_ offset: CGSize) -> CGSize {
            CGSize(width: min(max(offset.width, -limitX), limitX), height: min(max(offset.height, minDragY), limitY))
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
        .offset(x: (sides.leading - sides.trailing) / 2)
        .opacity(guide?.hidesBar == true ? 0 : 1)
        .allowsHitTesting(guide?.hidesBar != true)
        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
    }

    // MARK: Card

    private func callout(size: CGSize, rect: CGRect, top: CGFloat, bottom: CGFloat, entries: [CoachTarget: CoachTargetFrame]) -> some View {
        let wide = sizeClass != .compact
        let character = step.character
        let effectiveHeight = calloutHeights[index] ?? calloutHeight
        // Never taller than the box
        let characterHeight = min(wide ? 190 : 128, max(110, effectiveHeight - 20))
        let characterWidth = character.map { characterHeight * $0.aspect } ?? 0
        let edge = character.map { characterWidth * $0.edge } ?? 0     // what stands left of the card
        let reach = characterWidth - edge                              // his fingers, over the card
        // The card stays centred, so a phone leaves the same room on both sides of it for him to stand in
        // On a phone the card is as wide as the screen's margins allow and centred, with him peeking over its top edge, so the
        // text keeps the full width and the card lines up with the rest of the app's cards
        let phoneCard = !wide && character != nil
        let sides = Self.duoSideInsets
        let widest = size.width - sides.leading - sides.trailing - (character == nil || phoneCard ? 32 : 2 * (edge + 8))
        let peek = phoneCard ? characterHeight * 0.5 : 0
        // Larger text gets a wider card, so it does not grow tall enough to cover what it is about
        // On a phone the card takes all the width the engineer leaves (16 points of margin each side), so it sits against the
        // right margin with him standing in the room on its left; centred, it would be as narrow as that room is on both sides
        let cardWidth = max(0, min(wide ? 420 * min(max(textScale, 1), 1.35) : widest, 560))
        var centre = cardCenter(size: size, rect: rect, top: top, bottom: bottom, cardWidth: cardWidth, phoneCard: phoneCard, entries: entries, height: effectiveHeight + peek)
        // The room he needs above the card is part of its place, so the card itself sits lower by that much
        centre.y += peek / 2
        if sides.leading + sides.trailing > 0 {
            centre.x = min(max(centre.x, sides.leading + cardWidth / 2 + 8), size.width - sides.trailing - cardWidth / 2 - 8)
        }
        return card(leadingRoom: phoneCard ? 0 : reach)
            .frame(width: cardWidth)
            .fixedSize(horizontal: false, vertical: true)
            .transaction { $0.animation = nil }
            .litmusGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 0.75))
            // A card with nothing to use behind it keeps VoiceOver on itself. One with a highlighted part leaves it reachable
            .accessibilityAddTraits(step.target == nil ? .isModal : [])
            // Changes of a point or less are ignored: pixel rounding makes the height differ by a fraction with the
            // card's position, and following that moves the card, which changes the height again, for ever
            .onGeometryChange(for: CGFloat.self) { $0.size.height.rounded(.up) } action: { height in
                if abs(height - (calloutHeights[index] ?? 0)) > 1 {
                    calloutHeights[index] = height
                }
                if abs(height - calloutHeight) > 1 { calloutHeight = height }
            }
            // Out of the middle of the left edge
            .overlay(alignment: .leading) {
                if let character, !phoneCard {
                    CoachCharacterView(character: character, height: characterHeight)
                        .id(character)          // a new picture pops out again cleanly without ghosting the old pose
                        .offset(x: -edge)
                        .transaction { $0.animation = nil }
                        .transition(.identity)
                }
            }
            .background(alignment: .topLeading) {
                if let character, phoneCard {
                    CoachCharacterView(character: character, height: characterHeight)
                        .id(character)
                        .offset(x: 8, y: -peek)
                        .transaction { $0.animation = nil }
                        .transition(.identity)
                }
            }
            .scaleEffect(appeared || reduceMotion ? 1 : 0.94)
            .opacity(appeared ? 1 : 0)
            .position(centre)
            .animation(reduceMotion || !appeared ? nil : motion, value: centre)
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
        }
    }

    /// One button forward, always available: the tour only shows what each part does, and nothing has to be tried first
    /// (Apple's onboarding guidance: brief, and easy to skip or move through)
    private var primaryButton: some View {
        Button(isLast ? "Start Studying" : (index == 0 ? "Show Me" : "Next")) { next() }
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

    /// Positions the tutorial card clear of spotlight cutouts, safe areas, and active Explain controls.
    private func cardCenter(size: CGSize, rect: CGRect, top: CGFloat, bottom: CGFloat, cardWidth: CGFloat, phoneCard: Bool, entries: [CoachTarget: CoachTargetFrame], height: CGFloat) -> CGPoint {
        let defaultX = size.width / 2
        let half = height / 2
        let minY = top + half + 8
        let maxY = max(minY, size.height - bottom - half - 16)
        func clampedY(_ y: CGFloat) -> CGFloat { min(max(y, minY), maxY) }

        guard step.tab == .explain, rect != .zero else {
            return CGPoint(x: defaultX, y: cardY(size: size, rect: rect, top: top, bottom: bottom, height: height))
        }

        let promptRect = hole(for: .explainPrompt, in: entries).rect
        let micRect = hole(for: .explainMic, in: entries).rect
        let modesRect = hole(for: .explainModes, in: entries).rect

        if sizeClass != .compact {
            // Wide (iPad): anchor beside the left mode menu or below/left of the top-right radio card so none of the
            // Explain controls (mode menu, radio card, mic dock) are covered.
            func box(cx: CGFloat, cy: CGFloat) -> CGRect {
                CGRect(x: cx - cardWidth / 2, y: cy - half, width: cardWidth, height: height)
            }
            func isClear(_ candidate: CGRect, ignoring target: CoachTarget) -> Bool {
                let obstacles: [CGRect] = [
                    (CoachTarget.explainModes, modesRect),
                    (CoachTarget.explainPrompt, promptRect),
                    (CoachTarget.explainMic, micRect),
                ]
                    .filter { $0.0 != target && $0.1 != .zero }
                    .map(\.1)
                return obstacles.allSatisfy { !candidate.insetBy(dx: -12, dy: -12).intersects($0) }
            }

            if step.target == .explainModes {
                let cx = min(rect.maxX + 24 + cardWidth / 2, size.width - cardWidth / 2 - 16)
                let cy = clampedY(max(rect.midY, top + half + 16))
                if isClear(box(cx: cx, cy: cy), ignoring: .explainModes) {
                    return CGPoint(x: cx, y: cy)
                }
                let belowTop = max(rect.maxY, promptRect.maxY)
                let belowY = clampedY(belowTop + 20 + half)
                return CGPoint(x: defaultX, y: belowY)
            }

            // .explainMic on iPad: sit cleanly above the mic dock
            let upperFloor = max(modesRect == .zero ? top : modesRect.maxY, promptRect == .zero ? top : promptRect.maxY)
            let gap = rect.minY - upperFloor
            if gap >= height + 24 {
                return CGPoint(x: defaultX, y: clampedY((upperFloor + rect.minY) / 2))
            }
            return CGPoint(x: defaultX, y: clampedY(rect.minY - 20 - half))
        }

        // Compact (iPhone): keep clear of both the top radio card and the bottom mic dock (which also houses the keyboard button).
        let bottomControlMinY = micRect == .zero ? rect.minY : min(rect.minY, micRect.minY)
        if promptRect != .zero, bottomControlMinY - promptRect.maxY >= height + 24 {
            return CGPoint(x: defaultX, y: clampedY((promptRect.maxY + bottomControlMinY) / 2))
        }
        return CGPoint(x: defaultX, y: clampedY(bottomControlMinY - 20 - half))
    }

    /// Below the highlighted part when it fits there, else above it; dead centre when nothing is highlighted. A part too
    /// big for either keeps its highlight, and the card goes to the top, over its heading rather than its controls.
    private func cardY(size: CGSize, rect: CGRect, top: CGFloat, bottom: CGFloat, height: CGFloat) -> CGFloat {
        if rect == .zero { return size.height * 0.5 }
        let half = height / 2
        let roomBelow = size.height - bottom - rect.maxY - 36 >= height
        let roomAbove = rect.minY - top - 36 >= height
        // The chapter shelf is read top-down: the card sits above it, with the greeting and goal, so the shelf stays clear to tap.
        let above = step.target == .chapters ? roomAbove || !roomBelow : !roomBelow
        let y = above ? rect.minY - 20 - half : rect.maxY + 20 + half
        // The timer's highlight fills the phone, so the card sits at the very top, over the heading. Before iOS 26 a little higher
        // also clears the "Recommended" badge on the first row of tiles instead of clipping it.
        let lift: CGFloat = step.target == .timerCard && !roomBelow && !roomAbove && !LitmusTopControlsBar.isSupported ? 12 : 0
        return min(max(y, top + half + 8 - lift), size.height - bottom - half - 16)
    }

    // MARK: Positions

    /// The part of the screen kept bright and usable.
    private func spotlightHole(entries: [CoachTarget: CoachTargetFrame]) -> CoachHole {
        step.target.map { hole(for: $0, in: entries) } ?? .zero
    }

    private func hole(for target: CoachTarget, in entries: [CoachTarget: CoachTargetFrame]) -> CoachHole {
        guard let entry = entries[target], entry.frame.width > 0 else { return .zero }
        let rect = entry.frame.insetBy(dx: -8, dy: -8)
        let maxR = min(rect.width, rect.height) / 2
        let radius: CGFloat = switch entry.shape {
        case .capsule: maxR
        case .rounded(let r): min(r + 8, maxR)
        }
        return CoachHole(rect: rect, radius: radius)
    }

    private func finish() {
        onFinish()
    }
}

private struct CoachHole: Equatable {
    static let zero = CoachHole(rect: .zero, radius: 0)
    let rect: CGRect
    let radius: CGFloat
}

private extension View {
    /// The tour's button lettering: it follows the text size and never wraps or truncates
    func tourButtonText() -> some View {
        scaledFont(size: 15, weight: .semibold).lineLimit(1).fixedSize()
    }
}

/// The whole screen with rounded holes in it. Filled, or hit-tested, with the even-odd rule the holes stay open.
private struct FocusHoles: Shape {
    let holes: [CoachHole]
    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        for hole in holes {
            let r = min(hole.radius, min(hole.rect.width, hole.rect.height) / 2)
            path.addRoundedRect(in: hole.rect, cornerSize: CGSize(width: r, height: r), style: .continuous)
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

/// Hosts `CoachTourView` in its own view identity observing `CoachTourState.shared`.
struct CoachTourOverlayHost: View {
    let onStep: (AppNavigationTab) -> Void
    let onTrying: (Bool) -> Void
    let onFinish: () -> Void
    @ObservedObject private var tourState = CoachTourState.shared

    var body: some View {
        if tourState.isShowing {
            CoachTourView(onStep: onStep, onTrying: onTrying, onFinish: onFinish)
        }
    }
}
