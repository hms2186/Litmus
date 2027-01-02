//
//  ExplainView.swift
//  Prototype
//
//  Exact 1:1 Implementation of Figma Nodes:
//  - 1057:1533: New Explain Screen Revamp (Centered Hero, Left Floating Input Capsule, Top-Right Radio Tile, Bottom Floating Mic Dock)
//  - 1057:6056: Active Listening State (Radio says "I'm listening...", Listening status indicator, live transcription readout)
//  - 1057:4639: Waveform Equalizer & Left Transcription Card Layout
//  - 1057:1560: Native Transcription Card Toolbar (Mic, Pencil, Keyboard, Reset, Play, Done)
//  - 772:3540: "Good Try, Here's what you missed" Analysis & Action Buttons
//  - 802:3825: "USE REWARDS" Spend 3 Coins Modal
//  - 589:5305: "WHAT YOU MISSED" Reference View
//  - 626:3259: "Well Done!! You are clear now" Session Summary
//

import SwiftUI
import SwiftData
import AVFoundation
import TipKit

public enum ExplainInputMode: String, Identifiable, Hashable {
    case speak = "Speak"
    case write = "Write"
    case type = "Type"
    
    public var id: String { rawValue }
}

struct ExplainView: View {
    var customTopicText: String
    @ObservedObject var feedback: FeedbackViewModel
    var topic: NCERTTopic
    @Binding var driverName: String
    @Binding var studentCountry: StudentCountry
    @Binding var transcriptionText: String
    @Binding var isRecording: Bool
    @Binding var isActivelyExplaining: Bool
    @Binding var showTestButtons: Bool
    var coins: Int
    var spendCoins: (Int) -> Bool
    var coinsEarned: Int
    var studySeconds: Int = 0
    /// The engineer speaks only while the Explain tab is the one on screen.
    var isTabActive = true
    var onEvaluationComplete: ((Int, String) -> Void)?
    /// Called when an attempt is finished: whether it cleared the topic, and what to work on if not.
    var onExplanationResult: ((Bool, String?) -> Void)? = nil
    /// The summary is on screen: how long the explanation took, in seconds.
    var onSessionSummary: ((Int) -> Void)? = nil
    var onDone: () -> Void
    var onReset: () -> Void
    var onNavigateToRevise: (() -> Void)? = nil
    
    // Environment & Navigation
    @Environment(\.appTextScale) private var textScale
    @Environment(\.dismiss) private var dismiss
    /// Compact width (iPhone): the stage stacks the radio card over a row of modes. Regular width keeps the iPad layout.
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isCompact: Bool { sizeClass == .compact || isSideways }
    /// An iPhone on its side is about 400 pt high: what is stacked when upright goes side by side, whatever the phone's width
    private var isSideways: Bool { verticalSizeClass == .compact && isPhoneDevice && !DeviceKind.isDuo }
    /// The camera is on the left of an iPhone on its side
    @State private var cameraIsLeading = false
    /// The strip the system keeps free on each side of an iPhone on its side, in this layout's units
    @State private var sideInset: CGFloat = 0
    /// The radio card stands in the left corner, in line with the system's Back button; with the camera on that side, just clear of it
    private var sidewaysCardLeading: CGFloat { cameraIsLeading ? 2 : SystemBarMargin.sideways - sideInset }
    /// The same on the right: in line with Settings, or just clear of the camera
    private var sidewaysCardTrailing: CGFloat { cameraIsLeading ? SystemBarMargin.sideways - sideInset : 2 }
    private let reviewScrollTip = ReviewScrollTip()
    /// The review card's text is longer than the card, so it scrolls (the scroll tip is shown only then)
    @State private var debriefOverflows = false
    
    // State
    @StateObject private var speechRecorder = LiveSpeechRecorder()
    @State private var clarityScore: Int = 50 // 50: Initial/Recording, <80: Good Try, >=80: Well Done
    @State private var hasEvaluated: Bool = false
    @State private var isEvaluating: Bool = false
    @State private var inputMode: StudioInputMode = .voice
    @State private var activeInputMode: ExplainInputMode? = nil
    @State private var showRewardActionSheet: Bool = false
    @State private var showWhatYouMissedView: Bool = false
    /// Short revision cards for the topic, made from its textbook passage before the sheet opens
    @State private var missedCards: [FlashcardItem] = []
    @State private var showAnswerSheet = false
    @State private var showHintsCarousel: Bool = false
    @State private var hintsDismissed: Bool = false
    @State private var showSummary: Bool = false
    @State private var hintsPaid: Bool = false
    @State private var typedText: String = ""
    @State private var isListeningStage = false
    @State private var micAppeared = false
    @State private var showLeaveWarning = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The parts of the review the learner has opened with Show more
    /// The summary's optional points are open
    @State private var showsExtraIdeas = false
    @State private var expandedRows: Set<Int> = []
    @State private var debriefShown = false
    @StateObject private var voice = EngineerVoice()
    @State private var sketchText: String = ""
    @State private var sketchRecognition: Task<Void, Never>?
    @State private var showNotEnoughCoins: Bool = false
    @State private var showMicrophoneOff = false
    /// A tap on Speak is waiting for the microphone question, so a second tap does nothing
    @State private var askingForMicrophone = false
    @Environment(\.openURL) private var openURL
    /// The radio box's reply on the Write and Type screens when the answer is not enough to check yet.
    @State private var inputNotice: String?
    /// The stage's width, so the dock fits a narrow window.
    @State private var explainSeconds: Int = 0
    @State private var explainStartedAt = Date()
    /// The time of this topic's earlier attempts, so the summary and the daily goal count every try, not only the last
    @State private var explainBanked = 0
    @Environment(\.modelContext) private var modelContext
    @State private var latestEvaluationResult: StudioDebrief? = nil
    @FocusState private var isFieldFocused: Bool
    
    // Apple Pencil & Speech Audio Replay
    @StateObject private var sketch = SketchBoard()
    @State private var isPencilCanvasEmpty: Bool = true
    private var speechSynthesizer: AVSpeechSynthesizer { VoiceEngineService.replaySynthesizer }
    @State private var speechTask: Task<Void, Never>?
    @State private var lastSpokenLine = ""
    
    private enum StudioInputMode {
        case voice
        case pencil
        case keyboard
    }
    
    init(
        customTopicText: String = "",
        feedback: FeedbackViewModel,
        topic: NCERTTopic,
        driverName: Binding<String> = .constant("Aarushi"),
        studentCountry: Binding<StudentCountry> = .constant(.india),
        transcriptionText: Binding<String>,
        isRecording: Binding<Bool>,
        isActivelyExplaining: Binding<Bool> = .constant(false),
        showTestButtons: Binding<Bool> = .constant(false),
        coins: Int = 10,
        spendCoins: @escaping (Int) -> Bool = { _ in false },
        coinsEarned: Int = 0,
        studySeconds: Int = 0,
        isTabActive: Bool = true,
        onEvaluationComplete: ((Int, String) -> Void)? = nil,
        onExplanationResult: ((Bool, String?) -> Void)? = nil,
        onSessionSummary: ((Int) -> Void)? = nil,
        onDone: @escaping () -> Void,
        onReset: @escaping () -> Void = {},
        onNavigateToRevise: (() -> Void)? = nil
    ) {
        self.customTopicText = customTopicText
        self.feedback = feedback
        self.topic = topic
        self._driverName = driverName
        self._studentCountry = studentCountry
        self._transcriptionText = transcriptionText
        self._isRecording = isRecording
        self._isActivelyExplaining = isActivelyExplaining
        self._showTestButtons = showTestButtons
        self.coins = coins
        self.spendCoins = spendCoins
        self.coinsEarned = coinsEarned
        self.studySeconds = studySeconds
        self.isTabActive = isTabActive
        self.onEvaluationComplete = onEvaluationComplete
        self.onExplanationResult = onExplanationResult
        self.onSessionSummary = onSessionSummary
        self.onDone = onDone
        self.onReset = onReset
        self.onNavigateToRevise = onNavigateToRevise
    }
    
    private var activeTopicTitle: String {
        let t = customTopicText.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "Laws of Motion" : t
    }
    
    /// The engineer's pose for the current attempt. Engine topics follow the attempt machine and its Rule
    /// Engine outcome; other topics keep the score-based poses.
    private var activePose: EngineerPose {
        if feedback.engineTopicActive {
            switch feedback.machine.state {
            case .grading, .awaitingFollowUp, .reprompt:
                return .listening                // needs clarification / waiting for the student
            case .correcting:
                return .needsCorrection
            case .finished(let outcome):
                return outcome == .mastered || outcome == .likelyMastered ? .mastered : .needsCorrection
            case .ready, .offTopic, .blocked:
                break
            }
        } else if hasEvaluated {
            return clarityScore >= 80 ? .mastered : .needsCorrection
        }
        return isRecording || isActivelyExplaining ? .listening : .idle
    }

    // MARK: - Engine state (bound to FeedbackViewModel)

    /// The attempt state for topics the engine grades; nil for legacy topics.
    private var engineState: AttemptState? {
        feedback.engineTopicActive ? feedback.machine.state : nil
    }

    /// The debrief is showing: the engine finished the attempt, or it asked a follow-up or a correction
    /// (shown as the "Good try" debrief, as in the design) until the student answers again.
    private var evaluated: Bool {
        if let engineState {
            switch engineState {
            case .finished: return true
            case .awaitingFollowUp, .correcting: return !hintsDismissed
            default: return false
            }
        }
        return hasEvaluated
    }

    /// The hint carousel is showing: only when the student asked for hints.
    private var hintsVisible: Bool { showHintsCarousel }

    /// What the radio says on the stage: the engine's own line once an attempt is under way.
    private var stageRadioMessage: String {
        if let engineState, engineState != .ready { return feedback.radioPrompt }
        if let line = feedback.reviewPrompt(for: topic), engineState == nil { return line }
        return "“Radio check, please explain \(activeTopicTitle)”"
    }

    /// Starts a fresh answer. A pending follow-up or correction is kept; everything else is reset.
    /// The attempt cleared the topic (the debrief then offers the summary instead of hints).
    private var attemptPassed: Bool {
        if let engineState, case .finished(let outcome) = engineState {
            return outcome == .mastered || outcome == .likelyMastered
        }
        return engineState == nil && hasEvaluated && clarityScore >= 80
    }

    /// The feedback, hints or summary of a finished attempt is on screen
    private var reviewingResult: Bool { evaluated || showSummary || showHintsCarousel }

    /// Which full page the screen shows. One value, so the page is chosen in one place and animates as one change.
    private enum Page { case hints, summary, debrief, stage }

    private var page: Page {
        if hintsVisible { return .hints }
        if evaluated && showSummary { return .summary }
        if evaluated { return .debrief }
        return .stage
    }

    /// A new try starts its clock; what the tries before it took is kept.
    private func restartExplainClock() {
        explainBanked = explainSeconds
        explainStartedAt = Date()
    }

    private func resetExplainClock() {
        explainSeconds = 0
        explainBanked = 0
    }

    /// Leaves the explanation and returns to the Explain start page.
    private func leaveExplanation() {
        let wasReviewed = hasEvaluated
        stopRecordingIfNeeded()
        voice.stop()
        withAnimation(AppMotionSystem.fluidSpring) {
            showHintsCarousel = false
            showSummary = false
            hintsPaid = false
            typedText = ""
            sketchText = ""
            sketch.clear()
            hasEvaluated = false
            clarityScore = 50
            transcriptionText = ""
            isListeningStage = false
            activeInputMode = nil
            isActivelyExplaining = false
        }
        feedback.reset()
        resetExplainClock()
        if wasReviewed && isTabActive { CoachDemo.send(.explainReviewClosed) }
    }

    private func restartAttempt() {
        withAnimation(AppMotionSystem.fluidSpring) {
            showHintsCarousel = false
            showSummary = false
            hintsPaid = false
            typedText = ""
            sketchText = ""
            sketch.clear()
            hasEvaluated = false
            clarityScore = 50
            transcriptionText = ""
            isActivelyExplaining = true
            switch engineState {
            case .awaitingFollowUp, .correcting: hintsDismissed = true
            case .some: feedback.reset()
            case .none: break
            }
        }
        // Come back to the same way of answering: the Sketch or Type screen reopens, not the Speak stage
        switch inputMode {
        case .pencil: reopen(.write)
        case .keyboard: reopen(.type)
        case .voice: break
        }
    }

    private func reopen(_ mode: ExplainInputMode) {
        // Straight away, with the review leaving: waiting a beat showed the Speak stage for an instant between the two
        // screens, with the engineer sitting in the wrong place as the screen settled
        withAnimation(AppMotionSystem.snappy) {
            activeInputMode = mode
            isActivelyExplaining = true
        }
    }

    /// Hint cards for topics the engine does not grade: the topic's own flashcards.
    private var topicHintCards: [HintCard] {
        let cards = FlashcardLibrary.cards(for: topic).prefix(3)
        return cards.enumerated().map { index, card in
            HintCard(id: index, title: card.title, bodyText: card.body, indexLabel: "\(index + 1)/\(cards.count)", keywords: card.keywords)
        }
    }

    private var engineConcept: CompiledConcept? {
        CompiledCurriculumStore.shared.entry(forLabel: topic.title)?.concept
    }

    private var engineReport: EvaluationReport? {
        feedback.engineTopicActive ? feedback.decision?.report : nil
    }

    /// Display-only mapping from the Rule Engine outcome to this screen's 0-100 clarity ring.
    private func displayScore(for outcome: EvaluationOutcome) -> Int {
        switch outcome {
        case .mastered: return 100
        case .likelyMastered: return 90
        case .partial(let almostThere): return almostThere ? 70 : 40
        case .notYet, .needsCorrection, .needsClarification: return 30
        case .notGradable, .offTopic: return 0
        }
    }

    private func applyEngineState(_ state: AttemptState) {
        guard feedback.engineTopicActive else { return }
        switch state {
        case .ready:
            break
        case .grading:
            isEvaluating = true
            hintsDismissed = false
            showHintsCarousel = false
            showSummary = false
        case .reprompt, .offTopic, .blocked:
            isEvaluating = false
            if let mode = activeInputMode, mode != .speak { inputNotice = notice(for: state) }
            // A spoken answer that was empty, too short or off topic goes straight back to the Explain start page, with the
            // tab bar and the engineer's line there, instead of leaving a half-hidden screen behind
            if activeInputMode == nil, !isRecording, !isListeningStage {
                withAnimation(AppMotionSystem.fluidSpring) { isActivelyExplaining = false }
            }
        case .awaitingFollowUp, .correcting:
            isEvaluating = false
            hintsDismissed = false
            showSummary = false
            let report = feedback.decision?.report ?? EvaluationReport()
            latestEvaluationResult = StudioDebrief(
                score: 30,
                passedIB: !report.right.isEmpty,
                passedParakh: false,
                feynmanGap: report.missing.first ?? report.corrections.first ?? "",
                nextGuidingQuestion: report.followUp ?? report.vague.first ?? ""
            )
            isActivelyExplaining = true
            withAnimation(AppMotionSystem.fluidSpring) { clarityScore = 30 }
            onExplanationResult?(false, (report.corrections.first ?? report.missing.first).map(FeedbackPhrasing.shortNote))
        case .finished(let outcome):
            isEvaluating = false
            let report = feedback.decision?.report ?? EvaluationReport()
            let score = displayScore(for: outcome)
            latestEvaluationResult = StudioDebrief(
                score: score,
                passedIB: !report.right.isEmpty,
                passedParakh: outcome == .mastered || outcome == .likelyMastered,
                feynmanGap: report.missing.first ?? report.corrections.first ?? "",
                nextGuidingQuestion: report.vague.first ?? ""
            )
            hasEvaluated = true
            isActivelyExplaining = true
            showHintsCarousel = false
            withAnimation(AppMotionSystem.fluidSpring) { clarityScore = score }
            onEvaluationComplete?(score, activeTopicTitle)
            let passed = outcome == .mastered || outcome == .likelyMastered
            // A correct explanation goes straight to the well-done summary. The "Good try" review (missing, vague, right,
            // Try again, Get Hints) is for an answer that still has something to fix.
            if passed { withAnimation(.smooth(duration: 0.45)) { showSummary = true } }
            onExplanationResult?(passed, passed ? nil : (report.corrections.first ?? report.missing.first).map(FeedbackPhrasing.shortNote))
        }
    }

    /// "Time Taken to Explain" tile from the listening screen design.
    private func explainTimerTile(compact: Bool) -> some View {
        TimelineView(.periodic(from: explainStartedAt, by: 1)) { context in
            let seconds = max(0, Int(context.date.timeIntervalSince(explainStartedAt)))
            VStack(spacing: compact ? 0 : 4) {
                Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
                    .font(.system(size: compact ? 28 : 40, weight: compact ? .medium : .regular).monospacedDigit())
                    .foregroundStyle(.white)
                Text(compact ? "Time taken" : "Time Taken to Explain")
                    .scaledFont(size: compact ? 12 : 15)
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(.horizontal, compact ? 16 : 28)
            .padding(.vertical, compact ? 10 : 18)
            .litmusGlass(in: RoundedRectangle(cornerRadius: compact ? 18 : 24, style: .continuous))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Time taken to explain")
    }

    private var gradingOverlay: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
            Text("Checking your explanation…")
                .scaledFont(size: 20, weight: .semibold)
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 36)
        .padding(.vertical, 28)
        .litmusGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .accessibilityElement(children: .combine)
    }


    public var body: some View {
        ZStack {
            Color.clear
                .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.leading } action: { sideInset = $0 }
                .onCameraSide { cameraIsLeading = $0 }
            Color.black
                .ignoresSafeArea()
                // The tour moves on: a typing or sketch page opened while trying a step is taken off the stack
                .onReceive(NotificationCenter.default.publisher(for: .litmusCoachCloseScreens)) { _ in activeInputMode = nil }

            // The workspace belongs to the stage, where the engineer sits at the desk and listens. The review, summary
            // and hints are for reading, so they sit on the app's own backdrop
            if page == .stage {
                GeometryReader { geo in
                    Image("race_engineer_workspace_bg")
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
                .ignoresSafeArea()
                .transition(.opacity)
            } else {
                AppBackground()
                    .ignoresSafeArea()
                    .transition(.opacity)
            }
            
            switch page {
            case .hints:
                HintsView(
                    hintCards: HintCardBuilder.cards(state: feedback.machine.state, concept: engineConcept, decision: feedback.decision, fallback: topicHintCards, keywords: FlashcardLibrary.keywords(for: topic)),
                    coinBalance: coins,
                    onTryAgain: restartAttempt,
                    onSessionSummary: {
                        withAnimation(AppMotionSystem.fluidSpring) {
                            showHintsCarousel = false
                            showSummary = true
                            if clarityScore == 50 { clarityScore = 30 }
                        }
                    }
                )
            case .summary:
                // Mastered Session Summary (Figma 1264:3088) & Partial Mastery (Figma 1264:2793)
                wellDoneSummaryView
                    .screenChangeTransition()
            case .debrief:
                // Good Try Debrief (Figma 1264:2970)
                goodTryAnalysisView
                    .screenChangeTransition()
            case .stage:
                // Main Active Stage (Figma 1057:1533 / 1057:6056)
                explainRevampMainStage
                    .screenChangeTransition()
            }
            
            // Grading in progress: the on-device check can take a few seconds
            if isEvaluating {
                gradingOverlay
                    .transition(.opacity)
            }

            // Modal: USE REWARDS (Figma 802:3825)
            if showRewardActionSheet {
                Color.black.opacity(0.70)
                    .ignoresSafeArea()
                    .transition(.opacity)
                
                useRewardsModal
                    .transition(.scale(scale: 0.95).combined(with: .opacity))
            }
        }
        .animation(.smooth(duration: 0.45), value: page)
        .animation(.smooth(duration: 0.35), value: isEvaluating)
        .sheet(isPresented: $showAnswerSheet) { answerSheet }
        .sheet(isPresented: $showWhatYouMissedView) {
            NavigationStack {
                ZStack {
                    Color(red: 14/255, green: 14/255, blue: 16/255)
                        .ignoresSafeArea()
                    
                    ReviseFlashcardsView(
                        cognitiveTokens: .constant(7),
                        initialMode: .whatYouMissed(
                            missedCards
                        ),
                        onTryAgainInRadio: {
                            showWhatYouMissedView = false
                            withAnimation {
                                clarityScore = 50
                                transcriptionText = ""
                                isActivelyExplaining = true
                            }
                        },
                        onOpenDebrief: {
                            showWhatYouMissedView = false
                            withAnimation {
                                clarityScore = 90
                            }
                        }
                    )
                }
                // A sheet always has a visible way out besides swiping it down
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { showWhatYouMissedView = false } label: { Image(systemName: "xmark") }
                            .accessibilityLabel("Close")
                    }
                }
            }
            .presentationDragIndicator(.visible)
            .preferredColorScheme(.dark)
        }
        .task {
            // The radio clicks in as the screen opens, then the engineer speaks
            if isTabActive { StartLightsSound.shared.radioNotification() }
            speakRadioLine()
        }
        // The speech model is found and installed ahead of the first recording, so Speak starts at once
        .task { await speechRecorder.prepare() }
        .task(id: topic.id) {
            // Load an earlier review card or revisit flag before the first answer.
            if feedback.modelContext == nil { feedback.modelContext = modelContext }
            if case .ready = feedback.machine.state { feedback.prepare(topic: topic) }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        // While explaining, the navigation bar stays and carries the system's own back chevron (like Sketch and Type),
        // which asks before it throws an unfinished explanation away
        .toolbar {
            if (isActivelyExplaining || reviewingResult) && activeInputMode == nil {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        // Back from the hints is one step, to the review they were opened from: nothing is lost.
                        // Leaving the explanation or the review asks first, as it throws that away
                        if page == .hints {
                            withAnimation(AppMotionSystem.fluidSpring) { showHintsCarousel = false }
                        } else {
                            showLeaveWarning = true
                        }
                    } label: {
                        // A Label, as the system's own bar buttons use, so the bar sizes the button and its hover to a circle
                        Label("Back", systemImage: "chevron.backward")
                    }
                }
            }
        }
        .alert(reviewingResult ? "Leave this review?" : "Leave this explanation?", isPresented: $showLeaveWarning) {
            Button("Cancel", role: .cancel) {}
            Button("Leave", role: .destructive) {
                // Leaving the results ends the cycle, as Done does. An unfinished explanation only goes back to the start
                let reviewed = reviewingResult
                leaveExplanation()
                if reviewed && !CoachDemo.isRunning { onDone() }
            }
        } message: {
            Text(reviewingResult
                 ? "This feedback and these hints will not be kept."
                 : "What you have said so far will not be saved.")
        }
        .haptic(.impact(weight: .heavy), trigger: isRecording)
        .haptic(.impact(weight: .medium), trigger: activeInputMode)
        .navigationDestination(item: $activeInputMode) { mode in
            explainWorkstationScreen(for: mode)
                .minimalBackButton()
        }
        .onChange(of: feedback.machine.state) { _, state in applyEngineState(state) }
        .onChange(of: currentRadioMessage) { _, _ in speakRadioLine() }
        .onChange(of: activeInputMode) { _, mode in
            // Changing the way of answering silences the engineer at once and drops any line still waiting to start; the
            // new screen's line is spoken once, after the changes have settled, so quick switches never overlap
            speechTask?.cancel()
            voice.stop()
            VoiceEngineService.silence(speechSynthesizer)
            lastSpokenLine = ""
            if mode != nil { restartExplainClock() }
            speakRadioLine()
        }
        .onChange(of: showSummary) { _, showing in if showing { onSessionSummary?(explainSeconds) } }
        .onChange(of: topic.title) { _, _ in resetExplainClock() }
        .onAppear {
            if isTabActive {
                if reduceMotion { micAppeared = true }
                else {
                    micAppeared = false
                    withAnimation(.smooth(duration: 0.36).delay(0.06)) { micAppeared = true }
                }
            }
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-debugSummary") {
                hasEvaluated = true; clarityScore = 90; showSummary = true; isActivelyExplaining = true
            }
            #endif
        }
        // The stage changes are visual (the dock grows, the screen fades), so VoiceOver is told in words
        .onChange(of: isListeningStage) { _, listening in
            if listening {
                AccessibilityNotification.Announcement("Listening. Explain the topic in your own words.").post()
                // Tapping the microphone is the try. The tour must not wait for audio to start, which can be slow or fail
                CoachDemo.send(.explainSpeaking)
            } else if !isEvaluating && !evaluated && activeInputMode == nil {
                CoachDemo.send(.explainExitedMode)
            }
        }
        .onChange(of: isEvaluating) { _, checking in
            if checking {
                AccessibilityNotification.Announcement("Checking your explanation").post()
                CoachDemo.send(.explainChecking)
            }
        }
        .onChange(of: evaluated) { _, done in
            if done {
                AccessibilityNotification.Announcement("Feedback is ready").post()
                feedback.retireStoredReviewCard(topic: topic)
                CoachDemo.send(.explainChecked)
            }
        }
        .onChange(of: showHintsCarousel) { _, showing in
            if showing { AccessibilityNotification.Announcement("Hints").post() }
        }
        .onChange(of: showSummary) { _, showing in
            if showing { AccessibilityNotification.Announcement("Session summary").post() }
        }
        .onChange(of: isTabActive) { _, active in
            if active {
                StartLightsSound.shared.radioNotification(); lastSpokenLine = ""; speakRadioLine()
                if reduceMotion { micAppeared = true }
                else {
                    micAppeared = false
                    withAnimation(.smooth(duration: 0.36).delay(0.06)) { micAppeared = true }
                }
            } else {
                micAppeared = false
                isFieldFocused = false
                stopRecordingIfNeeded()
                speechTask?.cancel(); lastSpokenLine = ""; voice.stop(); VoiceEngineService.silence(speechSynthesizer)
                // Leaving Explain from the debrief, hints or summary starts fresh next time, instead of coming back to a stuck screen
                if reviewingResult { leaveExplanation() }
            }
        }
        .onChange(of: isRecording) { _, recording in if recording { voice.stop() } }
        .onChange(of: speechRecorder.speechRefused) { _, refused in
            guard refused else { return }
            speechRecorder.speechRefused = false
            withAnimation(.smooth(duration: 0.55)) {
                isListeningStage = false
                isActivelyExplaining = false
            }
            showMicrophoneOff = true
        }
        .alert("Litmus Can’t Hear You", isPresented: $showMicrophoneOff) {
            Button("Type Instead") {
                withAnimation(AppMotionSystem.snappy) {
                    activeInputMode = .type
                    inputMode = .keyboard
                    isActivelyExplaining = true
                }
            }
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("To explain aloud, allow the microphone and speech recognition for Litmus in Settings. You can also type your answer.")
        }
        .onChange(of: speechRecorder.isRecording) { _, recording in
            isRecording = recording
            if recording {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { isActivelyExplaining = true }
            }
        }
        .onChange(of: activeInputMode) { _, mode in
            // The tour's guide follows the way of answering that was opened
            if mode == .write { CoachDemo.send(.explainSketching) } else if mode == .type { CoachDemo.send(.explainTyping) }
            else if !isRecording && !isEvaluating && !evaluated { CoachDemo.send(.explainExitedMode) }
            CoachTourState.shared.explainCanvasActive = (mode == .write || mode == .type || isEvaluating || evaluated)
            if mode != nil {
                isActivelyExplaining = true
            } else if !isRecording && !evaluated && !isEvaluating {
                isActivelyExplaining = false
            }
        }
        .onChange(of: isEvaluating || evaluated) { _, busy in
            CoachTourState.shared.explainCanvasActive = (activeInputMode == .write || activeInputMode == .type || busy)
        }
        .onDisappear {
            // This page also goes away when the typing page slides in over it, which has just asked for the keyboard
            if activeInputMode == nil { isFieldFocused = false }
            stopRecordingIfNeeded()
            CoachTourState.shared.explainCanvasActive = false
        }
    }
    
    // MARK: - Explain stage and listening screen: one screen, so the character never moves
    // The engineer is drawn at the same size and place in both poses; tapping the mic only fades the
    // pose, swaps the left column and widens the dock.
    private var explainRevampMainStage: some View {
        ZStack {
            engineerFigure

            VStack(spacing: 0) {
                if isSideways {
                    // Waiting, the radio card stands in the left corner, level with the corner buttons. While listening Back is in
                    // that corner, and the two sides are as on an iPad: the topic and the timer on the left, the radio card on the
                    // right, both starting just under the buttons. Nothing stands over the character's face
                    ZStack(alignment: .topLeading) {
                        radioCard(message: currentRadioMessage ?? "", compact: true)
                            .frame(width: 260)
                            .fixedSize(horizontal: false, vertical: true)
                            .coachTarget(.explainPrompt, cornerRadius: 22, active: isTabActive && activeInputMode == nil && !isListeningStage)
                            .opacity(isListeningStage ? 0 : 1)
                            .accessibilityHidden(isListeningStage)
                        HStack(alignment: .top, spacing: 0) {
                            VStack(alignment: .leading, spacing: 12) {
                                topicHeading(size: 20)
                                explainTimerTile(compact: true)
                            }
                            .frame(width: 260, alignment: .leading)
                            .allowsHitTesting(false)
                            Spacer(minLength: 150)
                            radioCard(message: currentRadioMessage ?? "", compact: true)
                                .frame(width: 260)
                                .fixedSize(horizontal: false, vertical: true)
                                .coachTarget(.explainPrompt, cornerRadius: 22, active: isTabActive && activeInputMode == nil && isListeningStage)
                        }
                        .padding(.top, 62)
                        .opacity(isListeningStage ? 1 : 0)
                        .accessibilityHidden(!isListeningStage)
                    }
                    .padding(.leading, sidewaysCardLeading)
                    .padding(.trailing, sidewaysCardTrailing)
                    // Level with the corner buttons, and taking no height from the dock, which stands clear of it in the middle
                    .padding(.top, -58)
                    .frame(height: 0, alignment: .top)
                } else if isCompact && !isListeningStage {
                    // A phone: the radio card across the top, as while listening, and the ways to answer down with the mic,
                    // where the thumb is (the pill beside the card left too little width for either)
                    radioCard(message: currentRadioMessage ?? "", compact: true)
                        .frame(maxWidth: .infinity)
                        .coachTarget(.explainPrompt, cornerRadius: 22, active: isTabActive && activeInputMode == nil)
                        .padding(.horizontal, 16)
                        .padding(.top, Self.canvasTopInset - 38)
                } else if isCompact {
                    // Listening on a phone: the topic and the timer head the screen, with the radio card under them; a long
                    // topic wraps and pushes the card down. An iPhone Duo keeps the card on top
                    let heading = HStack(alignment: .center, spacing: 12) {
                        topicHeading(size: 22)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        explainTimerTile(compact: true)
                    }
                    .allowsHitTesting(false)
                    VStack(alignment: .leading, spacing: 14) {
                        if !DeviceKind.isDuo { heading }
                        radioCard(message: currentRadioMessage ?? "", compact: true)
                            .frame(maxWidth: .infinity)
                            .coachTarget(.explainPrompt, cornerRadius: 22, active: isTabActive && activeInputMode == nil)
                        if DeviceKind.isDuo { heading }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, Self.canvasTopInset - 38)
                } else {
                    HStack(alignment: .top, spacing: 20) {
                        ZStack(alignment: .topLeading) {
                            // An iPhone Duo keeps Sketch and Type beside the mic, open or closed
                            if !DeviceKind.isDuo {
                                modeSelectionButtons
                                    .coachTarget(.explainModes, cornerRadius: 36, active: isTabActive && activeInputMode == nil && !isListeningStage)
                                    .opacity(isListeningStage ? 0 : 1)
                                    .offset(x: isListeningStage ? -24 : 0)
                                    .allowsHitTesting(!isListeningStage)
                            }
                            VStack(alignment: .leading, spacing: DeviceKind.isDuo ? 12 : 24) {
                                topicHeading(size: DeviceKind.isDuo ? 24 : 34)
                                explainTimerTile(compact: DeviceKind.isDuo)
                            }
                            .frame(maxWidth: DeviceKind.isDuo ? 300 : 760, alignment: .leading)
                            .padding(.top, -28)
                            .opacity(isListeningStage ? 1 : 0)
                            .offset(x: isListeningStage ? 0 : 24)
                            .allowsHitTesting(false)
                        }
                        // Takes the room the radio card leaves, so on a narrow (portrait) screen the topic wraps instead of
                        // pushing the card off the edge
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        VStack(alignment: .trailing, spacing: 14) {
                            radioCard(message: currentRadioMessage ?? "", evenHeight: DeviceKind.isDuo && !isListeningStage)
                                .frame(width: DeviceKind.isDuo ? 300 : 330)
                                // It names the topic, so the tour keeps it readable while the learner starts explaining
                                .coachTarget(.explainPrompt, cornerRadius: 22, active: isTabActive && activeInputMode == nil)
                        }
                    }
                    .padding(.horizontal, 28)
                    // Clear of the back button, coin counter and settings button the app keeps in the top corners; a little higher
                    // while listening, where the topic and the timer sit nearer the top edge
                    .padding(.top, DeviceKind.isDuo ? (isListeningStage ? 16 : 24) : isListeningStage ? 70 : 100)
                }

                Spacer()

                VStack(spacing: 14) {
                    if isPhoneDevice && !isSideways && !isListeningStage && !CoachDemo.isRunning {
                        TipView(answerModeTip, arrowEdge: .bottom)
                            .padding(.horizontal, 24)
                            .transition(.opacity)
                    }
                    micDock
                }
                .padding(.bottom, isCompact ? (isListeningStage ? 20 : 16) : DeviceKind.isDuo ? 18 : (isListeningStage ? 56 : 40))
            }
            // This screen has no text field: a keyboard still on screen from another tab (the Home search, a typed answer)
            // must not lift the mic dock off the bottom edge
            .ignoresSafeArea(.keyboard)
        }
        .animation(.smooth(duration: 0.55), value: isListeningStage)
    }

    private var engineerFigure: some View {
        // Behind the dock, filling the screen; the same live character in both stages, so waiting -> listening is a pose
        // change, not a cut to another clip
        // Laid over a clear screen-sized frame, so the filled picture never widens the layout around it
        // (on a tall, narrow phone it would otherwise push the panels off both edges)
        GeometryReader { geo in
            // An open iPhone Duo's side bar takes one edge: the character stands in the middle of what is left, over the
            // dock, and the picture is drawn a little larger so it still reaches under the bar. Closed, it keeps its own size,
            // as on an iPhone, and only stands lower so the radio card clears its face
            let lean = DeviceKind.isDuo && !isCompact ? geo.safeAreaInsets.trailing - geo.safeAreaInsets.leading : 0
            Color.clear
                .overlay {
                    EngineerAvatarView(pose: isListeningStage ? .listening : .idle, isSpeaking: voice.isSpeaking, layout: .fill)
                        .scaleEffect(1 + abs(lean) / max(1, geo.size.width))
                        .offset(x: -lean / 2, y: DeviceKind.isDuo && isCompact ? 55 : 0)
                }
                .clipped()
                .ignoresSafeArea()
        }
    }

    /// The glass dock. Before speaking it is a small panel around a white mic; on Tap to speak the glass grows out from the
    /// mic into the transcript box while the mic slides to the right and turns red ("Tap to finish"). Plain Liquid Glass, no tint.
    private var micDock: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        // Widths are limits, not fixed sizes, so the dock never asks for more room than the screen has (portrait included)
        // An open iPhone Duo: a narrow panel around the mic, so the character shows on both sides of it; it widens for the words
        let dockMax: CGFloat = DeviceKind.isDuo && !isCompact ? (isListeningStage ? .infinity : 360) : isListeningStage ? 1080 : (isCompact ? (isPhoneDevice ? 300 : 260) : 590)
        return ZStack {
            // The words so far, in the part of the glass the mic has left
            HStack(spacing: 0) {
                Group {
                    let text = transcriptionText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if text.isEmpty {
                        Text("Your Transcription appears here")
                            .scaledFont(size: 19, weight: .medium)
                            .foregroundStyle(Color.white.opacity(0.55))
                    } else {
                        ScrollView(.vertical, showsIndicators: false) {
                            Text(text)
                                .scaledFont(size: 19, weight: .medium)
                                .foregroundStyle(.white)
                                .lineSpacing(4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .defaultScrollAnchor(.bottom)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.leading, isCompact ? 20 : 36)
                .padding(.vertical, isCompact ? 12 : 18)
                Color.clear.frame(width: isCompact ? 120 : 220)
            }
            .frame(maxWidth: .infinity)
            .frame(height: isCompact ? 140 : DeviceKind.isDuo ? 166 : 206)
            .opacity(isListeningStage ? 1 : 0)
            .allowsHitTesting(isListeningStage)

            micButton
                .frame(maxWidth: .infinity, alignment: isListeningStage ? .trailing : .center)
                .offset(x: isListeningStage ? (isCompact ? -16 : -40) : 0)

            // On an iPhone, typing is the one other way to answer. It is a secondary round glass button inside the same dock as the
            // microphone, level with the mic circle, instead of a separate control above it.
            if isPhoneDevice {
                if DeviceKind.canSketch {
                    sketchInsteadButton
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 18)
                        .offset(y: -13)
                        .opacity(isListeningStage ? 0 : 1)
                        .allowsHitTesting(!isListeningStage)
                }
                typeInsteadButton
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 18)
                    .offset(y: -13)
                    .opacity(isListeningStage ? 0 : 1)
                    .allowsHitTesting(!isListeningStage)
            }
        }
        .frame(maxWidth: dockMax)
        .frame(height: isCompact ? (isListeningStage ? 140 : 156) : DeviceKind.isDuo ? (isListeningStage ? 166 : 176) : (isListeningStage ? 206 : 190))
        // Liquid Glass (HIG): the standard regular material, applied straight to the panel that holds the controls, no tint or extra stroke
        .litmusGlass(in: shape)
        // The tour lights the glass itself, not the margin beside it
        .coachTarget(.explainMic, cornerRadius: 36, active: isTabActive && activeInputMode == nil)
        .scaleEffect(micAppeared || reduceMotion ? 1 : 0.96)
        .opacity(micAppeared || reduceMotion ? 1 : 0)
        // Sideways the transcription box ends where the topic and the radio card above it do
        .padding(.leading, isSideways && isListeningStage ? sidewaysCardLeading : isCompact ? 16 : DeviceKind.isDuo ? 28 : 36)
        .padding(.trailing, isSideways && isListeningStage ? sidewaysCardTrailing : isCompact ? 16 : DeviceKind.isDuo ? 28 : 36)
    }

    private var micButton: some View {
        // An open Duo's listening tile is lower, so its mic and ring are smaller
        let shortTile = DeviceKind.isDuo && !isCompact && isListeningStage
        return Button {
            if speechRecorder.isRecording || isListeningStage && isRecording {
                endListening()
            } else if isListeningStage {
                toggleRecording()
            } else {
                beginListening()
            }
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    PulsingMicRing(isRecording: isRecording)
                        .frame(width: isCompact ? 92 : shortTile ? 112 : 140, height: isCompact ? 92 : shortTile ? 112 : 140)
                        .opacity(isListeningStage ? 1 : 0)
                    Circle()
                        .fill(isListeningStage ? Color(red: 238/255, green: 0, blue: 0) : Color.white)
                        .frame(width: isCompact ? (isListeningStage ? 84 : 92) : shortTile ? 106 : (isListeningStage ? 132 : 124), height: isCompact ? (isListeningStage ? 84 : 92) : shortTile ? 106 : (isListeningStage ? 132 : 124))
                    Image(systemName: "mic.fill")
                        .font(.system(size: isCompact ? (isListeningStage ? 36 : 40) : (isListeningStage ? 56 : 54), weight: .semibold))
                        .foregroundStyle(isListeningStage ? Color.white : Color(red: 238/255, green: 0, blue: 0))
                }
                Text(isListeningStage && isRecording ? "Tap to finish" : "Tap to speak")
                    .scaledFont(size: isCompact ? 15 : (isListeningStage ? 20 : 14))
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .buttonStyle(.pressSpring)
        .contentShape(Circle())
        .contentShape(.hoverEffect, Circle())
        .hoverEffect(.lift)
        .accessibilityLabel(isListeningStage ? (isRecording ? "End recording and check my explanation" : "Start recording") : "Start voice explanation")
    }

    /// Nothing listens or is timed until the microphone is allowed: refused, the screen used to say "I'm listening..."
    /// and count the time with no way forward
    private func beginListening() {
        guard !askingForMicrophone else { return }
        answerModeTip.invalidate(reason: .actionPerformed)
        askingForMicrophone = true
        Task { @MainActor in
            defer { askingForMicrophone = false }
            guard await speechRecorder.microphoneAllowed() else { showMicrophoneOff = true; return }
            startListening()
        }
    }

    private func startListening() {
        voice.stop()
        inputMode = .voice
        transcriptionText = ""
        restartExplainClock()
        withAnimation(.smooth(duration: 0.55)) {
            isListeningStage = true
            isActivelyExplaining = true
        }
        toggleRecording()
    }

    private func endListening() {
        stopRecordingIfNeeded()
        evaluateTranscription()
        withAnimation(.smooth(duration: 0.55)) { isListeningStage = false }
    }

    // MARK: - What the engineer says

    private var debriefRadioMessage: String {
        if attemptPassed { return "“Well explained! Here’s how it went.”" }
        return engineState == nil ? "“Good try! Here’s what you missed. Try again.”" : "“\(feedback.radioPrompt)”"
    }

    /// The line in the radio box for the screen being shown. It is read aloud and revealed as it is spoken.
    private var currentRadioMessage: String? {
        if hintsVisible { return nil }
        // On the Type and Sketch screens the engineer asks for that way of answering
        if let mode = activeInputMode, mode != .speak {
            if let inputNotice { return "“\(inputNotice)”" }
            return "“\(modeLine(mode))”"
        }
        if evaluated { return showSummary ? "“\(summaryRadioLine)”" : debriefRadioMessage }
        if isListeningStage { return "“I’m listening...”" }
        let line = stageRadioMessage
        return line.hasPrefix("“") ? line : "“\(line)”"
    }

    /// What the engineer says on each answering screen: the same question, asked for the way the student is answering.
    private func modeLine(_ mode: ExplainInputMode) -> String {
        let base = stageRadioMessage.trimmingCharacters(in: CharacterSet(charactersIn: "“”\""))
        // A re-prompt from an earlier spoken answer ("I didn't catch that") is not the question for a written one
        var isReprompt = false
        switch engineState {
        case .some(.reprompt), .some(.offTopic), .some(.blocked), .some(.grading): isReprompt = true
        default: break
        }
        let question = base.hasPrefix("Radio check") || isReprompt ? "Explain \(activeTopicTitle) in your own words." : base
        switch mode {
        case .type: return "Type it out, take your time. \(question)"
        case .write: return "Sketch or write it with your Pencil or finger. \(question)"
        case .speak: return base
        }
    }

    /// Every trigger (the screen opening, the line changing, the tab coming back) lands here. They are coalesced
    /// into one start a moment later, and a line already spoken is not spoken again, so the engineer never doubles up.
    private func speakRadioLine() {
        speechTask?.cancel()
        if isTabActive, let line = currentRadioMessage, line != lastSpokenLine, !isListeningStage, !isRecording, !isEvaluating {
            voice.expect(line)
        }
        speechTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            guard isTabActive, let line = currentRadioMessage, !isListeningStage, !isRecording, !isEvaluating else {
                voice.stop()
                return
            }
            guard line != lastSpokenLine else { voice.clearPending(); return }
            lastSpokenLine = line
            voice.speak(line)
        }
    }

    // MARK: - Active Engineer Character Container (For Write & Type Screens)
    private func activeEngineerBox(width: CGFloat = 420, height: CGFloat = 530) -> some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.35)
            
            Image("race_engineer")
                .resizable()
                .scaledToFit()
                .frame(width: width, height: height, alignment: .bottom)
                .clipped()
        }
        .frame(width: width, height: height)
        .litmusGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 0.75)
        )
        .shadow(color: Color.black.opacity(0.40), radius: 24, y: 10)
    }
    
    // MARK: - Topic heading: one style on every Explain screen
    /// "Topic : <title>", the same size and weight wherever it appears. A long title wraps and is never cut off with
    /// dots: three lines hold the longest topic name, and the screen below gives way instead of squeezing it.
    private func topicHeading(size: CGFloat = 34) -> some View {
        Text("\(Text("Topic").foregroundStyle(Color(red: 255/255, green: 24/255, blue: 36/255)))\(Text(" : \(activeTopicTitle)").foregroundStyle(.white))")
            .scaledFont(size: size, weight: .regular)
            // Three lines hold the longest name at full width; an open Duo's narrow column takes as many as it needs
            .lineLimit(isCompact || DeviceKind.isDuo ? nil : 3)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
    }

    // MARK: - Mode menu (Figma "Explain": Speak, Sketch, Type in a vertical glass pill)
    private var modeSelectionButtons: some View {
        // Leading, so the three circles stay in one column when larger text makes the words different widths
        VStack(alignment: .leading, spacing: isCompact ? 8 : 10) {
            modeButton(.speak, icon: "mic.fill", label: "Speak", mode: .voice)
            if DeviceKind.canSketch { modeButton(.write, icon: "pencil.and.ruler.fill", label: "Sketch", mode: .pencil) }
            modeButton(.type, icon: "keyboard", label: "Type", mode: .keyboard)
        }
        .padding(isCompact ? 8 : 10)
        // The pill is a layer behind the three glass buttons, not a glass that wraps them, so each button's pointer
        // hover is drawn on the button itself
        .litmusGlassBackdrop(in: RoundedRectangle(cornerRadius: 36, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 36, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 0.75))
    }

    /// An iPhone's layout. What it can sketch is a separate question (DeviceKind.canSketch)
    private var isPhoneDevice: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    private let answerModeTip = AnswerModeTip()

    private func chooseMode(_ target: ExplainInputMode, mode: StudioInputMode) {
        if target == .speak {
            beginListening()
        } else {
            withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : AppMotionSystem.snappy) {
                activeInputMode = target
                inputMode = mode
                isActivelyExplaining = true
            }
        }
    }

    /// The keyboard button of the iPhone dock: a round glass button, labelled for VoiceOver, that opens the typed answer.
    private var typeInsteadButton: some View {
        Button {
            answerModeTip.invalidate(reason: .actionPerformed)
            chooseMode(.type, mode: .keyboard)
        } label: {
            Image(systemName: "keyboard")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
        }
        .litmusGlassStyle(prominent: false)
        .buttonBorderShape(.circle)
        .coachTarget(.explainModes, capsule: true, active: isTabActive && activeInputMode == nil && !isListeningStage)
        .accessibilityLabel("Type your answer instead")
    }

    /// A closed iPhone Duo's way to the sketch page: the same round button as Type, on the other side of the mic
    private var sketchInsteadButton: some View {
        Button {
            answerModeTip.invalidate(reason: .actionPerformed)
            chooseMode(.write, mode: .pencil)
        } label: {
            Image(systemName: "pencil.and.ruler.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
        }
        .litmusGlassStyle(prominent: false)
        .buttonBorderShape(.circle)
        .accessibilityLabel("Sketch your answer instead")
    }

    private func modeButton(_ target: ExplainInputMode, icon: String, label: String, mode: StudioInputMode) -> some View {
        let chosen = target == (activeInputMode ?? .speak)
        let choose = { chooseMode(target, mode: mode) }
        // A round glass button with its name beside it; the chosen one is the prominent button, the other two plain glass
        return HStack(spacing: isCompact ? 8 : 12) {
            Button(action: choose) {
                Image(systemName: icon)
                    .font(.system(size: isCompact ? 19 : 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: isCompact ? 44 : 52, height: isCompact ? 44 : 52)
            }
            .litmusGlassStyle(prominent: chosen)
            .buttonBorderShape(.circle)
            .accessibilityLabel("\(label) mode")

            Text(label)
                .scaledFont(size: isCompact ? 15 : 17, weight: chosen ? .semibold : .regular)
                .foregroundStyle(.white.opacity(chosen ? 1 : 0.85))
                // Wide enough for the word at any text size
                .fixedSize()
                .frame(minWidth: isCompact ? 44 : 60, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(perform: choose)
                .accessibilityHidden(true)
        }
        .padding(.trailing, 8)
    }

    // MARK: - Explain Workstation Screen (Pushed via NavigationStack with Native Apple Back Button)
    @ViewBuilder
    private func explainWorkstationScreen(for mode: ExplainInputMode) -> some View {
        Group {
            switch mode {
            case .speak:
                EmptyView()
            case .write, .type:
                explainCanvasScreen(for: mode)
            }
        }
        // The title is drawn with the page (see explainCanvasScreen) rather than by the bar, which slid it in late and made it jump
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.hidden, for: .tabBar)
        .toolbarVisibility(.visible, for: .navigationBar)
    }

    // MARK: - Dedicated Canvas Screen for Write & Type (Pushed via NavigationStack with Native Back Button)
    private func explainCanvasScreen(for mode: ExplainInputMode) -> some View {
        ZStack {
            // Authentic Ferrari Pit Wall Garage Atmosphere
            Color.black
                .ignoresSafeArea()
            
            GeometryReader { geo in
                Image("race_engineer_workspace_bg")
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            }
            .ignoresSafeArea()
            
            // Cinematic dark gradient overlay for optimal focus & contrast
            LinearGradient(
                colors: [
                    Color.black.opacity(0.35),
                    Color.black.opacity(0.55)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            
            // A Freeform-style canvas: the topic and the engineer's radio box are notes on it, Done and full screen sit in the corner
            freeformCanvas
        }
        // The title sits where the bar's own would, but is part of the page, so it arrives with it and never moves
        .overlay(alignment: .top) {
            // In the tour the guide bar has this spot, and a title would only show through it
            Text(CoachDemo.isRunning ? "" : (mode == .write ? "Sketch" : "Type"))
                .scaledFont(size: 17, weight: .semibold)
                .foregroundStyle(.white)
                .frame(minHeight: 50)
                // Level with Back and Done, whose bar sits lower when an iPhone is on its side
                .padding(.top, Self.canvasTopInset - (isSideways ? 30 : DeviceKind.isDuo ? 45 : 52))
                .accessibilityAddTraits(.isHeader)
                .ignoresSafeArea(.container)
                .allowsHitTesting(false)
        }
        // The bar floats over the page with no band of its own; Done sits in it at the top right
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .hideTopScrollEdgeEffect()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { submitWrittenAnswer() } label: {
                    // A symbol goes into an iPhone Duo's side bar; a word would stay on top, apart from Back (HIG)
                    if DeviceKind.isDuo { Label("Done", systemImage: "checkmark") } else { Text("Done") }
                }
                    .fontWeight(.semibold)
                    .buttonStyle(.borderedProminent)
                    .tint(AppTheme.accent)
            }
        }
        // Checking happens here, and the screen leaves only for the analysis, never back to the mic page
        .overlay {
            if isEvaluating {
                gradingOverlay.transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.3), value: isEvaluating)
        .onChange(of: evaluated) { _, done in
            if done {
                activeInputMode = nil
                // The answer has been handed in: the next time the Write or Type screen opens it is empty
                typedText = ""
                sketchText = ""
                sketch.clear()
            }
        }
        .onChange(of: typedText) { _, _ in inputNotice = nil }
        // The keyboard is asked for once the screen has finished sliding in: asking while it moves made the keyboard
        // flash up and drop away more than once
        .task {
            guard inputMode == .keyboard else { return }
            try? await Task.sleep(for: .milliseconds(450))
            // Asked again if the slide was still finishing and the request was dropped
            for _ in 0..<4 where !Task.isCancelled && activeInputMode != nil && !isFieldFocused {
                isFieldFocused = true
                try? await Task.sleep(for: .milliseconds(300))
            }
        }
        .onDisappear {
            activeInputMode = nil
            if !evaluated && !isEvaluating {
                isActivelyExplaining = false
            }
        }
    }
    
    // MARK: - Freeform-style canvas (Sketch and Type)

    private var freeformCanvas: some View {
        if isCompact { return AnyView(phoneCanvas) }
        return AnyView(tabletCanvas)
    }

    /// On a phone the radio card sits across the top and the page takes the rest, so a typed line is never squeezed
    /// beside the card and the card never hides what is written
    private var phoneCanvas: some View {
        ZStack(alignment: .top) {
            ZStack(alignment: .topLeading) {
                Color(white: 0.08).opacity(0.94)
                if inputMode != .pencil { canvasDotGrid }
            }
            .ignoresSafeArea()

            // Sideways the card goes beside the page: the keyboard leaves no height for both. One layout that changes, so a turn
            // of the phone keeps the text field and its keyboard
            let layout = isSideways ? AnyLayout(HStackLayout(alignment: .top, spacing: 0)) : AnyLayout(VStackLayout(spacing: 8))
            layout {
                radioCard(message: currentRadioMessage ?? "“\(stageRadioMessage)”", compact: true)
                    .frame(width: isSideways ? 260 : nil)
                    .padding(.leading, isSideways ? sidewaysCardLeading : 16)
                    .padding(.trailing, isSideways ? 8 : 16)
                    // Clear of the keyboard; a long line scrolls inside the card
                    .padding(.bottom, isSideways ? 8 : 0)
                canvasInteractiveContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .bottomLeading) {
                        if inputMode == .pencil { sketchReadout.padding(.horizontal, 16).padding(.bottom, 140) }
                    }
            }
            .padding(.top, Self.canvasTopInset + (CoachDemo.isRunning ? 104 : isSideways ? 26 : 4))
            // Sideways the camera takes a strip of one side, which nothing may run under
            .ignoresSafeArea(.container, edges: isSideways ? .vertical : Self.noteEdges)
        }
    }

    /// What the handwriting reads as, kept short; it scrolls when it is longer
    private var sketchReadout: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("What I can read on your page")
                .scaledFont(size: 13, weight: .semibold)
                .foregroundStyle(.white.opacity(0.6))
            ScrollView(.vertical, showsIndicators: true) {
                Text(sketchText.isEmpty ? "Your handwriting and text boxes appear here" : sketchText)
                    .scaledFont(size: 17)
                    .foregroundStyle(sketchText.isEmpty ? .white.opacity(0.45) : .white)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 72)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(maxWidth: 560, alignment: .leading)
        .litmusGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var tabletCanvas: some View {
        return ZStack(alignment: .topLeading) {
            // The page itself runs edge to edge, under the navigation bar, the home indicator and the keyboard, so the
            // keyboard's bar floats over the page instead of leaving a band of another colour beneath it
            ZStack(alignment: .topLeading) {
                Color(white: 0.08).opacity(0.94)
                // In Sketch the dots belong to the scrolling, zooming page (drawn inside the canvas); in Type they are fixed
                if inputMode != .pencil { canvasDotGrid }
            }
            .ignoresSafeArea()

            // What is typed or drawn stays above the keyboard, so the last lines are never hidden behind it
            canvasInteractiveContent
                // Type starts right under the bar, and its lines stop short of the radio card on the right
                .padding(.top, inputMode == .keyboard ? Self.canvasTopInset : 0)
                .padding(.trailing, inputMode == .keyboard ? (DeviceKind.isDuo ? 360 : 400) : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea(.container, edges: Self.noteEdges)

            // The notes sit clear of the navigation bar by a fixed amount, so nothing moves when the bar settles in during the push
            ZStack(alignment: .topLeading) {
            if inputMode == .pencil {
                // What the handwriting reads as, kept short; it scrolls when it is longer
                VStack {
                    Spacer()
                    VStack(alignment: .leading, spacing: 4) {
                        Text("What I can read on your page")
                            .scaledFont(size: 13, weight: .semibold)
                            .foregroundStyle(.white.opacity(0.6))
                        ScrollView(.vertical, showsIndicators: true) {
                            Text(sketchText.isEmpty ? "Your handwriting and text boxes appear here" : sketchText)
                                .scaledFont(size: 17)
                                .foregroundStyle(sketchText.isEmpty ? .white.opacity(0.45) : .white)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 72)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .frame(maxWidth: 560, alignment: .leading)
                    .litmusGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .padding(.leading, 20)
                    // Clear of the floating pencil tool picker along the bottom
                    .padding(.bottom, 120)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            // The engineer's radio box is a note on the canvas, which can be dragged anywhere on it; it names the topic and is read aloud
            FreeformNote(alignment: .topTrailing) {
                radioCard(message: currentRadioMessage ?? "“\(stageRadioMessage)”", compact: true, evenHeight: DeviceKind.isDuo)
                    .frame(width: DeviceKind.isDuo ? 300 : 340)
            }
            }
            .padding(.horizontal, 40)
            .padding(.top, Self.canvasTopInset + 8)
            // On the Type screen the keyboard takes half the height, and the radio card needs the rest to show its line
            .padding(.bottom, inputMode == .keyboard ? 0 : 44)
            .ignoresSafeArea(.container, edges: Self.noteEdges)
        }
    }

    /// The notes on the canvas run to every edge, except on iPhone Duo, where the system's side bar keeps its strip
    private static var noteEdges: Edge.Set { DeviceKind.isDuo ? .vertical : .all }

    /// The window's top inset plus the navigation bar, measured once, so the notes never shift while the push settles.
    private static var canvasTopInset: CGFloat {
        let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first(where: \.isKeyWindow)
        return (window?.safeAreaInsets.top ?? 24) + 50
    }

    /// The faint dot grid of a Freeform board
    private var canvasDotGrid: some View {
        Canvas { context, size in
            let spacing: CGFloat = 28
            var y: CGFloat = spacing / 2
            while y < size.height {
                var x: CGFloat = spacing / 2
                while x < size.width {
                    context.fill(Path(ellipseIn: CGRect(x: x - 1.2, y: y - 1.2, width: 2.4, height: 2.4)), with: .color(.white.opacity(0.14)))
                    x += spacing
                }
                y += spacing
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: - Canvas Interactive Content (Accepts Pencil Drawing & Keyboard Text)
    private var canvasInteractiveContent: some View {
        ZStack(alignment: .topLeading) {
            // Text Area Layer (Keyboard Mode Only - Write Mode has NO text inside the box)
            if inputMode == .keyboard {
                ZStack(alignment: .topLeading) {
                    if typedText.isEmpty {
                        Text("Type your explanation here...")
                            .scaledFont(size: 20, weight: .regular)
                            .foregroundStyle(Color.white.opacity(0.40))
                            .padding(20)
                            .allowsHitTesting(false)
                    }
                    
                    TextEditor(text: $typedText)
                        .focused($isFieldFocused)
                        .scaledFont(size: 20, weight: .regular)
                        .lineSpacing(6)
                        .foregroundStyle(Color.white)
                        .scrollContentBackground(.hidden)
                        .padding(16)
                        .writingToolsBehavior(.disabled)
                }
            }
            
            // The sketch page (PaperKit)
            if inputMode == .pencil {
                sketchPage
                    .padding(10)
            }
        }
    }

    
    @ViewBuilder
    private var sketchPage: some View {
        let changed = {
            isPencilCanvasEmpty = sketch.isEmpty
            inputNotice = nil
            scheduleSketchRecognition()
        }
        PaperSketchView(sketch: sketch.paper)
            .onAppear { sketch.onChange = changed }
    }

    // MARK: - Left Card: Race Engineer (Used for Passed / Failed States)
    private var raceEngineerCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Race Engineer")
                    .scaledFont(size: 26, weight: .bold)
                    .foregroundStyle(Color.white)
                
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            
            // Character with Video
            ZStack(alignment: .bottom) {
                EngineerAvatarView(pose: activePose, isSpeaking: voice.isSpeaking, layout: .fit)
                    .frame(maxWidth: .infinity, maxHeight: 380)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            
            Spacer(minLength: 4)
        }
        .frame(height: 480)
        .litmusGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 0.75)
        )
        .shadow(color: Color.black.opacity(0.30), radius: 20, y: 10)
    }
    
    // MARK: - Right Top Radio Card (Figma 1057:1533, 1057:6056)
    /// `evenHeight` gives the card one height whatever it says, for an open iPhone Duo's Explain, Sketch and Type screens
    private func radioCard(message: String, compact: Bool = false, evenHeight: Bool = false) -> some View {
        // The closed Duo and an iPhone on its side are short: the bars share the name's row and the card is tighter, so the
        // character shows beside or under it and the keyboard does not cover it
        let tight = compact && isCompact && (DeviceKind.isDuo || isSideways)
        return VStack(alignment: .leading, spacing: tight ? 8 : 12) {
            // Row 1: name and "Radio"
            HStack(alignment: tight ? .center : .top) {
                if compact && isCompact || DeviceKind.isDuo {
                    // On a phone the name and "Radio" share one line to leave room for the page below
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(driverName.isEmpty ? "Aarushi" : driverName)
                            .scaledFont(size: 20, weight: .bold)
                            .foregroundStyle(Color(red: 255/255, green: 24/255, blue: 36/255))
                        Text("Radio")
                            .scaledFont(size: 17, weight: .bold)
                            .foregroundStyle(Color.white)
                            .fixedSize()
                    }
                    // The name keeps one line, and the bars take what is left
                    .lineLimit(1)
                    .layoutPriority(1)
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(driverName.isEmpty ? "Aarushi" : driverName)
                            .scaledFont(size: 23, weight: .bold)
                            .foregroundStyle(Color(red: 255/255, green: 24/255, blue: 36/255))
                        
                        Text("Radio")
                            .scaledFont(size: 18, weight: .bold)
                            .foregroundStyle(Color.white)
                    }
                }
                if tight {
                    // At least enough bars to read as a radio, however long the name is
                    RadioEqualizerWaveformView(isRecording: isRecording || isActivelyExplaining, isActive: isRecording || voice.isSpeaking)
                        .frame(minWidth: 60)
                        .padding(.leading, 12)
                } else {
                    Spacer()
                }
            }
            
            // Row 2: Live Animated Equalizer Waveform Bars across the card (Figma 1057:1533, 1057:6056); Sketch and Type show them too
            if !tight {
                RadioEqualizerWaveformView(isRecording: isRecording || isActivelyExplaining, isActive: isRecording || voice.isSpeaking)
            }
            
            // Row 3: Radio Message Quote
            // The whole line is laid out from the start and the words appear in place as they are spoken, so the card never resizes
            let parts = voice.displayParts(for: message)
            let line = Text("\(Text(parts.shown).foregroundStyle(Color.white))\(Text(parts.hidden).foregroundStyle(Color.clear))")
                .scaledFont(size: isCompact || DeviceKind.isDuo ? 17 : 19, weight: .medium)
            // The card is as tall as its line, up to about six lines. A longer one scrolls inside it, with the scroll bar
            // shown so that it is clear there is more to read; so does any line when there is less room than that
            if evenHeight {
                // Four lines' room; a longer line is set a little smaller instead of making the card taller
                line.lineLimit(6)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .frame(height: 86 * max(1, textScale), alignment: .topLeading)
            } else {
                RadioLine(maxHeight: (compact && isCompact ? 112 : 144) * max(1, textScale)) { line }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, tight ? 10 : 16)
        .litmusGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 0.75)
        )
        .shadow(color: Color.black.opacity(0.25), radius: 16, y: 8)
    }
    
    // MARK: - Helper Design Components (Figma 1264:2970 & 1264:3088)
    /// The summary's rows: what was covered, then anything still needed, then the rest of the lesson. `isOptional` is
    /// true for an idea that is not needed to pass, which must never look like a mistake.
    private var resolvedConcepts: [(title: String, isMastered: Bool, isOptional: Bool)] {
        if let points = feedback.lessonPoints {
            let needed = points.needed + points.choices.flatMap(\.points)
            return points.covered.map { ($0, true, false) } + needed.map { ($0, false, false) }
                + points.more.map { ($0, false, true) }
        }
        // No engine report: one row for the topic itself. (This used to name fixed concepts such as "Newton's First Law"
        // whatever the topic was.)
        guard !activeTopicTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        return [(activeTopicTitle, clarityScore >= 80 || latestEvaluationResult?.passedParakh == true, false)]
    }
    
    private var debriefDiagnosticRows: (passed: String, vague: String, missing: String) {
        if let report = engineReport {
            // From the Rule Engine's report, the compiled concept and the student's own words (see DebriefComposer)
            let rows = DebriefComposer.rows(report: report, outcome: feedback.decision?.outcome,
                                            concept: feedback.activeConcept, answers: feedback.attemptAnswers,
                                            points: feedback.lessonPoints)
            return (rows.right, rows.vague, rows.missing)
        }
        // The engine produced no report for this answer
        let debrief = latestEvaluationResult
        let gap = (debrief?.feynmanGap ?? "").replacingOccurrences(of: #"^\d+\.\s*"#, with: "", options: .regularExpression)
        let next = (debrief?.nextGuidingQuestion ?? "").replacingOccurrences(of: #"^\d+\.\s*"#, with: "", options: .regularExpression)
        return ("", next, gap)
    }
    
    private var hasMissedConcepts: Bool {
        resolvedConcepts.contains(where: { !$0.isMastered })
    }
    
    private var masteredCount: Int {
        resolvedConcepts.filter({ $0.isMastered }).count
    }
    
    // MARK: - Debrief (Figma "Good try": missing, vague and right, then Try again / Get Hints)
    // Proportions follow the design: the panel is 63% of the width and 72% of the height, the radio box
    // sits to its right and the engineer bottom-right.
    /// The radio column and the gap beside it, on the review screen in landscape
    private static let sideColumn: CGFloat = 330 + 20

    @ViewBuilder
    private var goodTryAnalysisView: some View {
        if isSideways {
            sidewaysReviewContent
        } else if isCompact {
            phoneReviewContent
        } else {
            GeometryReader { geo in
                reviewContent(portrait: geo.size.height > geo.size.width)
            }
        }
    }

    /// The review on an iPhone: a smaller heading, the radio card across the full width, the card of findings taking the
    /// rest, and two buttons that share the width. The iPad layout's fixed 330-pt card and 34-pt heading do not fit.
    private var phoneReviewContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            topicHeading(size: 22)
                .padding(.horizontal, 20)
                .padding(.top, DeviceKind.isDuo ? 24 : Self.canvasTopInset - 66)
            radioCard(message: debriefRadioMessage, compact: true)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.top, 14)
            debriefPanel
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, 14)
            if debriefOverflows && !CoachDemo.isRunning {
                // Inline, so it covers nothing: just under the card, pointing up at it
                TipView(reviewScrollTip, arrowEdge: .top)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            }
            debriefButtons
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, DeviceKind.isDuo ? 12 : 24)
        }
        // Nothing hides them on the way out: when the Duo opens or closes, the leaving layout goes after the new one has
        // appeared, and that left the review blank
        .onAppear {
            debriefShown = false
            expandedRows = []
            Task { @MainActor in withAnimation(.smooth(duration: 0.5)) { debriefShown = true } }
        }
    }

    /// The review on an iPhone on its side: the findings take the height on the left, the radio card and the buttons are beside them
    private var sidewaysReviewContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            sidewaysHeading
            HStack(alignment: .top, spacing: 12) {
                debriefPanel
                VStack(spacing: 12) {
                    radioCard(message: debriefRadioMessage, compact: true)
                    Spacer(minLength: 0)
                    debriefButtons.lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(width: Self.sidewaysColumn)
            }
        }
        .padding(.leading, 2)
        .padding(.trailing, 8)
        .padding(.top, -42)
        .padding(.bottom, 8)
        .onAppear {
            debriefShown = false
            expandedRows = []
            Task { @MainActor in withAnimation(.smooth(duration: 0.5)) { debriefShown = true } }
        }
    }

    private static let sidewaysColumn: CGFloat = 320

    /// On the line of Back, the coins and Settings, and clear of them
    private var sidewaysHeading: some View {
        topicHeading(size: 20).padding(.leading, 28).padding(.trailing, 170)
    }

    /// Laid out as the session summary is, so the two read as one pair of screens: the topic heading, then the big card on
    /// the left with the radio card beside it, tops level, and the buttons centred underneath.
    private func reviewContent(portrait: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // A long title takes a second line instead of being cut off
            topicHeading(size: DeviceKind.isDuo && !portrait ? 28 : 34)
                .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in portrait ? width : width * 0.62 }
                .padding(.horizontal, 28)
                .padding(.top, DeviceKind.isDuo && !portrait ? 16 : 42)

            if portrait {
                radioCard(message: debriefRadioMessage)
                    .frame(width: 330)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, 28)
                    .padding(.top, 20)
                debriefPanel
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 28)
                    .padding(.top, 20)
            } else {
                HStack(alignment: .top, spacing: 20) {
                    debriefPanel
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(spacing: 0) {
                        radioCard(message: debriefRadioMessage)
                            .frame(width: 330)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .frame(width: 330)
                }
                .padding(.horizontal, 28)
                .padding(.top, 20)
            }

            Spacer(minLength: 20)

            debriefButtons
                .frame(maxWidth: .infinity)
                // Centred under the card they act on, not under the whole screen
                .padding(.trailing, portrait ? 0 : Self.sideColumn)
                .padding(.bottom, 40)
        }
        // The artwork is cut off flat below the waist and at the right, so it stands on the screen's own edges, where
        // the cuts cannot be seen. Placed any higher it looks lifted and floating
        .background {
            if !portrait {
                GeometryReader { screen in
                    Image("engineer_confused")
                        .resizable()
                        .scaledToFit()
                        .frame(height: screen.size.height * (DeviceKind.isDuo ? 0.42 : 0.5))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        // Nothing hides them on the way out: when the Duo opens or closes, the leaving layout goes after the new one has
        // appeared, and that left the review blank
        .onAppear {
            debriefShown = false
            expandedRows = []
            Task { @MainActor in withAnimation(.smooth(duration: 0.5)) { debriefShown = true } }
        }
    }

    /// Try again and Get Hints (or Session Summary), below the card like the session summary's buttons, so the card's
    /// whole height is for the text.
    private var debriefButtons: some View {
        HStack(spacing: isCompact ? 12 : 20) {
                if !isCompact { Spacer() }
                Button { restartAttempt() } label: {
                    Text("Try again")
                        .scaledFont(size: 18, weight: .medium)
                        .foregroundStyle(.white)
                        .frame(width: isCompact ? nil : 140, height: isCompact ? 48 : 42)
                        .frame(maxWidth: isCompact ? .infinity : nil)
                }
                // One prominent button: Try again is the main action only while the attempt has not passed
                .litmusGlassStyle(prominent: !attemptPassed)
                .buttonBorderShape(.capsule)
                if attemptPassed {
                    Button {
                        withAnimation(.smooth(duration: 0.45)) { showSummary = true }
                    } label: {
                        Text("Session Summary")
                            .scaledFont(size: 18, weight: .medium)
                            .foregroundStyle(.white)
                            .frame(width: isCompact ? nil : 164, height: isCompact ? 48 : 42)
                            .frame(maxWidth: isCompact ? .infinity : nil)
                    }
                    .litmusProminentGlassButton()
                    .buttonBorderShape(.capsule)
                    .tint(AppTheme.accent)
                } else {
                    Button { getHints() } label: {
                        HStack(spacing: 8) {
                            // Hints already paid for open again for nothing, and the button says so
                            Text(hintsPaid && !CoachDemo.isRunning ? "Show Hints" : "Get Hints")
                                .scaledFont(size: 18, weight: .medium)
                            // The tour charges nothing, so it shows no price
                            if CoachDemo.isRunning {
                                Text("Free")
                                    .scaledFont(size: 18, weight: .bold)
                                    .foregroundStyle(AppTheme.focusGold)
                            } else if !hintsPaid {
                                miniCoin
                                Text("\(StudyProgressManager.hintCost)")
                                    .scaledFont(size: 18, weight: .bold)
                                    .foregroundStyle(AppTheme.focusGold)
                            }
                        }
                        .foregroundStyle(.white)
                        .frame(width: isCompact ? nil : 156, height: isCompact ? 48 : 42)
                        .frame(maxWidth: isCompact ? .infinity : nil)
                    }
                    .litmusGlassButton()
                    .buttonBorderShape(.capsule)
                }
                if !isCompact { Spacer() }
            }
    }

    private var debriefPanel: some View {
        let rows = debriefDiagnosticRows
        return VStack(alignment: .leading, spacing: 16) {
            debriefStatus
            ScrollView {
            // The rows scroll when the learner opens more than the card holds
            VStack(alignment: .leading, spacing: 20) {
                // A wrong idea the learner stated is not something "missing"
                debriefRow(order: 0, icon: "xmark.square", color: Color(red: 233/255, green: 30/255, blue: 30/255), // Not "missed": the grader can fail to accept something the learner did say
                           title: hasWrongIdea ? "What was wrong" : !attemptPassed && feedback.lessonPoints?.hasGaps == true ? "What you could say" : "What was missing",
                           // Enough lines open that the points to say are seen without tapping
                           text: rows.missing.isEmpty ? (attemptPassed ? "Nothing missing: you covered the main ideas." : "I could not check this answer against the topic. Try again in your own words.") : rows.missing, preview: 5)
                Divider().overlay(Color.white.opacity(0.15))
                debriefRow(order: 1, icon: "exclamationmark.triangle.fill", color: AppTheme.focusGold, title: "What to improve",
                           text: rows.vague.isEmpty ? (attemptPassed ? "Nothing vague: your explanation was clear." : "Add a little more detail, step by step.") : rows.vague, preview: 1)
                Divider().overlay(Color.white.opacity(0.15))
                debriefRow(order: 2, icon: rows.passed.isEmpty || !hasRightIdea ? "minus.square" : "checkmark.square.fill",
                           color: rows.passed.isEmpty || !hasRightIdea ? Color.white.opacity(0.55) : Color(red: 58/255, green: 221/255, blue: 1/255), title: "What was right",
                           text: rows.passed.isEmpty ? "You haven’t explained a key idea clearly yet." : rows.passed, preview: 2)
                // An earlier answer on this topic, shown only when this one is not right: what was said last time
                if !attemptPassed, let earlier = feedback.reviewCard {
                    Divider().overlay(Color.white.opacity(0.15))
                    debriefRow(order: 3, icon: "clock.arrow.circlepath", color: Color.white.opacity(0.7),
                               title: "What you said on \(earlier.answeredOn.formatted(date: .abbreviated, time: .omitted))",
                               text: earlier.transcripts.joined(separator: " "), preview: 2)
                }
            }
            // Room for the scroll bar beside the text
            .padding(.trailing, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(.smooth(duration: 0.4), value: rows.missing + rows.vague + rows.passed)
            }
            .defaultScrollAnchor(.top)
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: Bool.self) { $0.contentSize.height > $0.containerSize.height + 4 } action: { _, overflows in
                debriefOverflows = overflows
            }
            .onScrollPhaseChange { _, phase in
                if phase == .interacting { reviewScrollTip.invalidate(reason: .actionPerformed) }
            }
            // HIG (Scroll views): the system's own cues. The scroll bar flashes when the review appears
            .scrollIndicatorsFlash(onAppear: true)
        }
        .padding(.leading, isCompact ? 18 : 28)
        .padding(.trailing, isCompact ? 8 : 16)
        .padding(.vertical, isCompact ? 16 : 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .litmusGlass(in: RoundedRectangle(cornerRadius: isCompact ? 28 : 36, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: isCompact ? 28 : 36, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 0.75))
        .alert("Not Enough Coins", isPresented: $showNotEnoughCoins) {
            Button("OK") {}
        } message: {
            Text("Hints cost \(StudyProgressManager.hintCost) coins. Finish a focus session to earn more.")
        }
    }

    /// A stored mistake the learner stated, or a sentence the textbook goes against (`EvaluationReport.disputed`)
    private var hasWrongIdea: Bool { !(engineReport?.corrections.isEmpty ?? true) || !(engineReport?.disputed.isEmpty ?? true) }
    private var hasRightIdea: Bool { !(engineReport?.right.isEmpty ?? true) }

    /// The result in words, first on the review screen, so it is never left to be worked out from the three lines
    private var debriefStatus: some View {
        let text: String
        if attemptPassed {
            text = "Passed"
        } else if case .awaitingFollowUp = engineState {
            text = "Not passed yet: one more question to answer"
        } else if hasWrongIdea {
            text = "Not passed yet: one idea needs fixing"
        } else {
            text = "Not passed yet"
        }
        return Label(text, systemImage: attemptPassed ? "checkmark.seal.fill" : "arrow.counterclockwise.circle.fill")
            .scaledFont(size: 24, weight: .bold)
            .foregroundStyle(attemptPassed ? Color(red: 58/255, green: 221/255, blue: 1/255) : AppTheme.focusGold)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    /// One part of the review: a heading, then a short view of it. Anything longer is one tap away (HIG, Layout:
    /// progressive disclosure), whole: points are never counted instead of shown, and sentences are never cut off.
    private func debriefRow(order: Int, icon: String, color: Color, title: String, text: String, preview: Int) -> some View {
        let parts = text.components(separatedBy: "\n• ")
        var lead = parts[0]
        let points = Array(parts.dropFirst())
        let open = expandedRows.contains(order)
        // Closed, a point is its idea alone; the learner's own words come with it when opened
        let began = lead.range(of: " You began with “")
        if !open, let began { lead = String(lead[..<began.lowerBound]) }
        let shown = (open ? points : Array(points.prefix(preview))).map { open ? $0 : String($0.prefix { $0 != "\n" }) }
        let more = points.count - min(points.count, preview)
        let hidesWords = began != nil || points.contains { $0.contains("\n") }
        let toggleTitle = open ? "Show less" : (more > 0 ? "Show \(more) more" : "Show what you said")

        return VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(title).scaledFont(size: 20, weight: .semibold).foregroundStyle(.white)
            } icon: {
                Image(systemName: icon).scaledFont(size: 19, weight: .semibold).foregroundStyle(color)
            }
            .accessibilityAddTraits(.isHeader)
            if !lead.isEmpty {
                Text(lead)
                    .scaledFont(size: 19)
                    .foregroundStyle(.white.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(shown.enumerated()), id: \.offset) { _, point in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("•").scaledFont(size: 19).foregroundStyle(.white.opacity(0.6)).accessibilityHidden(true)
                    Text(point)
                        .scaledFont(size: 19)
                        .foregroundStyle(.white.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if more > 0 || hidesWords {
                Button(toggleTitle) {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.35)) {
                        if open { expandedRows.remove(order) } else { expandedRows.insert(order) }
                    }
                }
                .scaledFont(size: 17, weight: .semibold)
                .buttonStyle(.borderless)
                .tint(Color(red: 100/255, green: 181/255, blue: 255/255))
                // At least 44 pt to hit (HIG, Buttons)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityLabel("\(toggleTitle), \(title)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(debriefShown ? 1 : 0)
        .offset(y: (debriefShown || reduceMotion) ? 0 : 14)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.5).delay(0.15 + Double(order) * 0.14), value: debriefShown)
    }

    private var miniCoin: some View {
        ZStack {
            Circle().fill(AppTheme.focusGold).frame(width: 24, height: 24)
            Text("$").scaledFont(size: 14, weight: .bold).foregroundStyle(Color(red: 150/255, green: 100/255, blue: 10/255))
        }
    }

    /// Hints cost 3 coins, charged once per attempt.
    private func getHints() {
        if !hintsPaid {
            guard spendCoins(StudyProgressManager.hintCost) else { showNotEnoughCoins = true; return }
            hintsPaid = true
        }
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : AppMotionSystem.fluidSpring) { showHintsCarousel = true }
    }

    // MARK: - Dynamic Debrief Feedback Rows for Well Done / Mastery
    private var wellDoneFeedbackRows: [(isPassed: Bool, label: String, detail: String)] {
        if let report = engineReport {
            return report.right.map { (true, "What you got right", $0) }
                + report.corrections.map { (false, "Fix this", $0) }
                + report.missing.map { (false, "What is missing", $0) }
                + report.vague.map { (false, "Be more specific", $0) }
                + report.conflicts.map { (false, "Check this", $0) }
        }
        // No engine report: only what is known, the topic itself and whether it was cleared (these rows used to carry
        // invented detail for a few fixed topics such as motion, money and light)
        return resolvedConcepts.map { concept in
            concept.isMastered ? (true, "What you got right", concept.title) : (false, "Needs review", concept.title)
        }
    }

    // MARK: - Session summary (Figma: times, radio line, coins, per-concept status, Revise / Done)
    @ViewBuilder
    private var wellDoneSummaryView: some View {
        if isSideways {
            sidewaysSummaryContent
        } else if isCompact {
            phoneSummaryContent
        } else {
            GeometryReader { geo in
                summaryContent(portrait: geo.size.height > geo.size.width)
            }
        }
    }

    /// The session summary on an iPhone on its side: Key Ideas take the height on the left, the rest is beside them
    private var sidewaysSummaryContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            sidewaysHeading
            HStack(alignment: .top, spacing: 12) {
                perConceptPanel
                VStack(spacing: 10) {
                    // Scrolls when larger text needs more than the height there is; the buttons stay in view
                    ScrollView {
                        VStack(spacing: 10) {
                            radioCard(message: "“\(summaryRadioLine)”", compact: true).fixedSize(horizontal: false, vertical: true)
                            summaryTimes(tileHeight: 60)
                            summaryCoins
                        }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    summaryButtons
                }
                .frame(width: Self.sidewaysColumn)
            }
        }
        .padding(.leading, 2)
        .padding(.trailing, 8)
        .padding(.top, -42)
        .padding(.bottom, 8)
    }

    private func summaryTimes(tileHeight: CGFloat) -> some View {
        HStack(spacing: 10) {
            timeTile(seconds: explainSeconds, label: "EXPLAIN TIME", width: nil, height: tileHeight, timeSize: 26, labelSize: 13)
            timeTile(seconds: studySeconds, label: "FOCUS TIME", width: nil, height: tileHeight, timeSize: 26, labelSize: 13)
        }
    }

    private var summaryCoins: some View {
        HStack {
            Text("\(Text("Coins Gained: ").foregroundStyle(.white))\(Text("+\(coinsEarned)").foregroundStyle(AppTheme.focusGold))")
                .scaledFont(size: 17, weight: .regular)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            summaryStreakBadge
                .scaleEffect(0.7, anchor: .trailing)
        }
    }

    private var summaryButtons: some View {
        HStack(spacing: 10) {
            // The side column is too narrow for both words
            phoneSummaryButton(isSideways ? "Answer" : "Your Answer", style: .quiet) { showAnswerSheet = true }
                .accessibilityLabel("Your Answer")
                .accessibilityHint("Shows the text of your answer that was graded")
            phoneSummaryButton("Revise", style: .quiet) {
                if let onNavigateToRevise { onNavigateToRevise() } else { getHints() }
            }
            phoneSummaryButton("Done", style: .main) { onDone() }
        }
    }

    /// The session summary on an iPhone: heading, radio card, the two times side by side, coins and streak on one line,
    /// the Key Ideas card taking the rest, and three buttons that share the width.
    private var phoneSummaryContent: some View {
        // The closed iPhone Duo is shorter than an iPhone, so the tiles and margins give their height to Key Ideas
        let tileHeight: CGFloat = DeviceKind.isDuo ? 64 : 76
        return VStack(alignment: .leading, spacing: 0) {
            topicHeading(size: 22)
                .padding(.horizontal, 20)
                .padding(.top, DeviceKind.isDuo ? 24 : Self.canvasTopInset - 66)
            radioCard(message: "“\(summaryRadioLine)”", compact: true)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.top, 14)
            summaryTimes(tileHeight: tileHeight)
                .padding(.horizontal, 16)
                .padding(.top, 12)
            summaryCoins
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .frame(minHeight: 36)
            perConceptPanel
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, 6)
            summaryButtons
            .padding(.horizontal, 16)
            .padding(.top, DeviceKind.isDuo ? 12 : 14)
            .padding(.bottom, DeviceKind.isDuo ? 12 : 24)
        }
    }

    private enum PhoneButtonStyle { case main, quiet }

    private func phoneSummaryButton(_ title: String, style: PhoneButtonStyle, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .scaledFont(size: 17, weight: .medium)
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                // The Duo's glass button adds its own padding round the label: 36 makes it the usual 50 pt large button
                .frame(maxWidth: .infinity, minHeight: DeviceKind.isDuo ? 36 : 48)
        }
        .litmusGlassStyle(prominent: style == .main)
        .buttonBorderShape(.capsule)
    }

    private func summaryContent(portrait: Bool) -> some View {
        // An open iPhone Duo in landscape is too short for the iPad's stacked column, which pushed the buttons off screen
        let short = DeviceKind.isDuo && !portrait
        return VStack(alignment: .leading, spacing: 0) {
            // The heading, then the status card on the left (the same big card as the review screen) and, on the right,
            // the radio line, the coins and the two time tiles stacked beneath them
            // A long title takes a second line instead of being cut off
            topicHeading(size: DeviceKind.isDuo && !portrait ? 28 : 34)
                .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in portrait ? width : width * 0.62 }
                .padding(.horizontal, 28)
                .padding(.top, DeviceKind.isDuo && !portrait ? 16 : 42)

            if portrait {
                // Portrait: the radio line and the coins and times sit side by side above the status card, which takes the rest
                HStack(alignment: .top, spacing: 20) {
                    // The times and the coins on the left, the radio card on the right, tops level
                    VStack(alignment: .leading, spacing: 10) {
                        timeTile(seconds: explainSeconds, label: "EXPLAIN TIME")
                        timeTile(seconds: studySeconds, label: "FOCUS TIME")
                        Text("\(Text("Coins Gained: ").foregroundStyle(.white))\(Text("+\(coinsEarned)").foregroundStyle(AppTheme.focusGold))")
                            .scaledFont(size: 24, weight: .regular)
                            .frame(width: 257)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    radioCard(message: "“\(summaryRadioLine)”")
                        .frame(width: 330)
                        .fixedSize(horizontal: false, vertical: true)
                }

                .padding(.horizontal, 28)
                .padding(.top, 20)
                perConceptPanel
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 28)
                    .padding(.top, 20)
            } else {
            HStack(alignment: .top, spacing: 20) {
                    perConceptPanel
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(alignment: .trailing, spacing: short ? 10 : 14) {
                        radioCard(message: "“\(summaryRadioLine)”")
                            .frame(width: 330)
                            // Full height: this column is squeezed by the row, which used to cut the line off
                            .fixedSize(horizontal: false, vertical: true)
                        VStack(spacing: 2) {
                            Text("\(Text("Coins Gained: ").foregroundStyle(.white))\(Text("+\(coinsEarned)").foregroundStyle(AppTheme.focusGold))")
                                .scaledFont(size: short ? 22 : 26, weight: .regular)
                                .contentTransition(.numericText())
                                .animation(reduceMotion ? nil : AppMotionSystem.snappy, value: coinsEarned)
                            Text(coinsEarned > 0 ? "1 coin for each timer checkpoint passed" : "Pass a timer checkpoint to earn coins")
                                .scaledFont(size: 15)
                                .foregroundStyle(.white.opacity(0.75))
                        }
                        .frame(width: 330)
                        // One above the other, centred under the coins. 90 high rather than 110, so the column ends beside
                        // the Key Ideas panel and the buttons stay where they are
                        if short {
                            HStack(spacing: 10) {
                                timeTile(seconds: explainSeconds, label: "EXPLAIN TIME", width: nil, height: 76, timeSize: 26, labelSize: 13)
                                timeTile(seconds: studySeconds, label: "FOCUS TIME", width: nil, height: 76, timeSize: 26, labelSize: 13)
                            }
                            .frame(width: 330)
                            summaryStreakBadge.frame(width: 330)
                        } else {
                            timeTile(seconds: explainSeconds, label: "EXPLAIN TIME", height: 90).frame(width: 330)
                            timeTile(seconds: studySeconds, label: "FOCUS TIME", height: 90).frame(width: 330)
                        }
                        // No spacer after this: its gap alone moved the buttons down
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, short ? 12 : 20)
    
            }

            Spacer(minLength: short ? 16 : 20)

            // One prominent button (Done, the usual way out); Revise is the quieter second choice
            HStack(spacing: 20) {
                Button { showAnswerSheet = true } label: {
                    Text("Your Answer")
                        .scaledFont(size: 18, weight: .medium)
                        .foregroundStyle(.white)
                        .frame(width: 140, height: 42)
                }
                .litmusGlassButton()
                .buttonBorderShape(.capsule)
                .accessibilityHint("Shows the text of your answer that was graded")
                Button {
                    if let onNavigateToRevise { onNavigateToRevise() } else { getHints() }
                } label: {
                    Text("Revise")
                        .scaledFont(size: 18, weight: .medium)
                        .foregroundStyle(.white)
                        .frame(width: 140, height: 42)
                }
                .litmusGlassButton()
                .buttonBorderShape(.capsule)
                Button { onDone() } label: {
                    Text("Done")
                        .scaledFont(size: 18, weight: .medium)
                        .foregroundStyle(.white)
                        .frame(width: 140, height: 42)
                }
                .litmusProminentGlassButton()
                .buttonBorderShape(.capsule)
                .tint(AppTheme.accent)
            }
            // Centred on the screen
            .frame(maxWidth: .infinity)
            .padding(.bottom, short ? 20 : 40)
        }
        // The running streak, in the bottom-right corner (above the buttons when the page is narrow, so they never touch)
        .overlay(alignment: .bottomTrailing) {
            // On a short page it sits in the column instead
            if !short {
                summaryStreakBadge
                .padding(.trailing, 28)
                .padding(.bottom, portrait ? 112 : 40)
            }
        }
    }

    /// "5-day streak" with a flame, from the days in a row, up to today, on which the daily goal was filled
    @ViewBuilder
    private var summaryStreakBadge: some View {
        let days = StudyProgressManager.shared.streakDays
        if days > 0 {
            HStack(spacing: 10) {
                StreakFlame(letter: "", size: 34)
                Text(days == 1 ? "1-day streak" : "\(days)-day streak")
                    .scaledFont(size: 22, weight: .semibold)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .litmusGlass(in: Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(days) day streak")
        }
    }

    private var summaryRadioLine: String {
        let rows = resolvedConcepts
        guard !rows.isEmpty else { return feedback.engineTopicActive ? feedback.radioPrompt : "Well done!" }
        let covered = rows.filter(\.isMastered).count
        let needed = rows.filter { !$0.isMastered && !$0.isOptional }.count
        let points = covered == 1 ? "1 point" : "\(covered) points"
        if needed > 0 { return "\(points) covered. Check the ones marked Needed to pass." }
        if rows.contains(where: \.isOptional) { return "You passed with \(points) covered. Well done!" }
        return covered == 1 ? "You covered the main point. Well done!" : "All \(points) covered. Well done!"
    }

    private func timeTile(seconds: Int, label: String, width: CGFloat? = 257, height: CGFloat = 110,
                          timeSize: CGFloat = 32, labelSize: CGFloat = 22) -> some View {
        VStack(spacing: 4) {
            Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
                .font(.system(size: timeSize, weight: .regular).monospacedDigit())
                .foregroundStyle(.white)
                .contentTransition(.numericText())
            Text(label)
                .scaledFont(size: labelSize, weight: .regular)
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(width: width, height: height)
        .frame(maxWidth: width == nil ? .infinity : nil)
        .litmusGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// The latest answer the app graded, in a standard sheet: a navigation title, a Done button, a drag indicator, and a
    /// medium detent that opens to large for a long answer. The text can be selected and copied. Earlier tries are not
    /// shown: the learner wants the answer they ended with, though some ticks may have come from an earlier one.
    private var answerSheet: some View {
        // Every reply that was graded, in order: a follow-up adds to the explanation before it, it does not replace it
        let typed = transcriptionText.trimmingCharacters(in: .whitespacesAndNewlines)
        let answers = feedback.attemptAnswers.isEmpty ? [typed].filter { !$0.isEmpty } : feedback.attemptAnswers
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if answers.isEmpty {
                        Text("There is no answer text to show.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(answers.enumerated()), id: \.offset) { _, answer in
                            Text(answer)
                                .font(.body)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("Your Answer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Nothing is saved or finished here, so the sheet closes with Close on the leading edge (HIG: Sheets)
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { showAnswerSheet = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }

    private func ideaRow(_ concept: (title: String, isMastered: Bool, isOptional: Bool)) -> some View {
        let symbol = concept.isMastered ? "checkmark.circle.fill" : concept.isOptional ? "plus.circle" : "exclamationmark.triangle.fill"
        let tint = concept.isMastered ? Color(red: 58/255, green: 221/255, blue: 1/255)
            : concept.isOptional ? Color.white.opacity(0.6) : AppTheme.focusGold
        let status = concept.isMastered ? "covered" : concept.isOptional ? "more in this lesson, not needed to pass" : "needed to pass"
        let needed = !concept.isMastered && !concept.isOptional
        return HStack(alignment: .firstTextBaseline, spacing: isCompact ? 10 : 14) {
            Image(systemName: symbol)
                .font(.system(size: isCompact ? 20 : 24))
                .foregroundStyle(tint)
                .frame(width: isCompact ? 26 : 32)
            // Whole text, never cut off with "…": the list scrolls instead
            VStack(alignment: .leading, spacing: 2) {
                Text(concept.title)
                    .scaledFont(size: isCompact ? 17 : 20, weight: .regular)
                    .foregroundStyle(.white.opacity(concept.isOptional ? 0.8 : 1))
                    .fixedSize(horizontal: false, vertical: true)
                // On a phone the word goes under the idea, so the idea keeps the full width
                if needed && isCompact {
                    Text("Needed to pass")
                        .scaledFont(size: 14, weight: .medium)
                        .foregroundStyle(AppTheme.focusGold)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // The green tick already says it was covered; only a gap in what was needed gets a word
            if needed && !isCompact {
                Text("Needed to pass")
                    .scaledFont(size: 18, weight: .medium)
                    .foregroundStyle(AppTheme.focusGold)
                    .fixedSize()
            }
        }
        // One element for VoiceOver: the idea and where it stands, not a loose symbol and two texts
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(concept.title), \(status)")
    }

    private var perConceptPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Key Ideas")
                .scaledFont(size: 20, weight: .semibold)
                .foregroundStyle(.white)
            // Every idea is listed: the list scrolls inside the panel instead of being cut at four rows
            ScrollView {
              VStack(alignment: .leading, spacing: 12) {
                let rows = resolvedConcepts
                ForEach(Array(rows.filter { !$0.isOptional }.enumerated()), id: \.offset) { _, concept in
                    ideaRow(concept)
                }
                // The learner has passed without these, so they stay closed until asked for
                let extras = rows.filter(\.isOptional)
                if !extras.isEmpty {
                    Button(showsExtraIdeas ? "Hide optional points"
                           : extras.count == 1 ? "Show 1 optional point" : "Show \(extras.count) optional points") {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.35)) { showsExtraIdeas.toggle() }
                    }
                    .scaledFont(size: 17, weight: .semibold)
                    .buttonStyle(.borderless)
                    .tint(Color(red: 100/255, green: 181/255, blue: 255/255))
                    // At least 44 pt to hit (HIG, Buttons)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                    if showsExtraIdeas {
                        ForEach(Array(extras.enumerated()), id: \.offset) { _, concept in
                            ideaRow(concept)
                        }
                    }
                }
              }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.visible)
            .scrollIndicatorsFlash(onAppear: true)
        }
        // Compact: the heading and the first row sit close together so more ideas fit before the list scrolls
        .padding(.horizontal, isCompact ? 18 : 28)
        .padding(.vertical, isCompact ? 16 : 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .litmusGlass(in: RoundedRectangle(cornerRadius: isCompact ? 28 : 36, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: isCompact ? 28 : 36, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 0.75))
        // Closed again for the next summary
        .onDisappear { showsExtraIdeas = false }
    }

    // MARK: - Modal: USE REWARDS (Figma 802:3825)
    private var useRewardsModal: some View {
        VStack(spacing: 20) {
            Text("USE REWARDS")
                .scaledFont(size: 17, weight: .bold)
                .foregroundStyle(Color.white)
                .padding(.top, 24)
            
            HStack(spacing: 6) {
                Text("Spend 3")
                    .scaledFont(size: 16, weight: .regular)
                    .foregroundStyle(Color.white.opacity(0.85))
                
                Text("🪙")
                    .scaledFont(size: 16)
                
                Text("to reveal answers")
                    .scaledFont(size: 16, weight: .regular)
                    .foregroundStyle(Color.white.opacity(0.85))
            }
            
            VStack(spacing: 12) {
                // "Retry without Answers" (Official Apple Bordered)
                Button("Retry without Answers") {
                    withAnimation {
                        showRewardActionSheet = false
                        clarityScore = 50
                        transcriptionText = ""
                        isActivelyExplaining = true
                    }
                }
                .litmusGlassButton()
                .buttonBorderShape(.capsule)
                .controlSize(.regular)
                .tint(AppTheme.accent)
                .frame(maxWidth: .infinity)
                
                // "Accept" (Official Apple Bordered Prominent)
                Button("Accept") {
                    showRewardActionSheet = false
                    // The topic's own deck lines, those about the ideas the engine found missing or wrong first
                    let report = feedback.decision?.report
                    let gaps = (report?.missing ?? []) + (report?.corrections ?? [])
                    missedCards = engineConcept.map {
                        ShortCards.reviewCards(conceptId: $0.conceptId, topic: activeTopicTitle, passage: $0.cardText, focus: gaps)
                    } ?? []
                    withAnimation { showWhatYouMissedView = true }
                }
                .litmusProminentGlassButton()
                .buttonBorderShape(.capsule)
                .controlSize(.regular)
                .tint(AppTheme.accent)
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .frame(width: 320)
        .litmusGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 0.75)
        )
        .shadow(color: Color.black.opacity(0.50), radius: 24, y: 12)
    }
    
    // MARK: - Recording & Real NaturalLanguage Evaluation Pipeline
    /// Stops the recorder if it is running. Used by every exit path: it can never start a recording,
    /// which is what crashed when the listening screen closed after End.
    private func stopRecordingIfNeeded() {
        if speechRecorder.isRecording { speechRecorder.stopRecording() }
    }

    /// Starts or stops the recorder. `isRecording` follows the recorder (see `onChange` below), so the
    /// screen never disagrees with the microphone, e.g. when speech permission is refused.
    private func toggleRecording() {
        if speechRecorder.isRecording {
            speechRecorder.stopRecording()
        } else {
            speechRecorder.contextualStrings = feedback.speechHints(for: topic)
            transcriptionText = ""
            speechRecorder.toggleRecording { text in
                transcriptionText = text
            }
        }
    }
    
    /// Recognises the handwriting a moment after the last stroke, so the Sketch screen shows it.
    private func scheduleSketchRecognition() {
        sketchRecognition?.cancel()
        sketchRecognition = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.8))
            guard !Task.isCancelled else { return }
            let words = await sketch.recognisedText()
            guard !Task.isCancelled else { return }
            sketchText = words
        }
    }

    /// Sends the spoken answer to the v4.0 engine through the view model; the UI reacts to its state.
    private func evaluateTranscription() {
        explainSeconds = explainBanked + max(0, Int(Date().timeIntervalSince(explainStartedAt)))
        isEvaluating = true
        isActivelyExplaining = true
        Task { @MainActor in
            stopRecordingIfNeeded()
            // The last words arrive a moment after the microphone stops
            await speechRecorder.waitUntilFinalized()
            let text = transcriptionText.trimmingCharacters(in: .whitespacesAndNewlines)
            transcriptionText = text
            feedback.evaluate(text, topic: topic, confidence: speechRecorder.finalConfidence)
            // A re-prompt (empty or too-short answer) never reaches grading, so nothing else would clear this.
            isEvaluating = feedback.isEvaluating
            if let state = engineState, activeInputMode == nil {
                switch state {
                case .reprompt, .offTopic, .blocked:
                    withAnimation(AppMotionSystem.fluidSpring) { isActivelyExplaining = false }
                default: break
                }
            }
        }
    }

    /// Done on the Write and Type screens. An answer that is not enough is answered in the radio box, on the
    /// same screen; an answer that can be checked is graded here and the screen leaves only for the analysis.
    private func submitWrittenAnswer() {
        inputNotice = nil
        isActivelyExplaining = true
        sketchRecognition?.cancel()
        Task { @MainActor in
            let answer: String
            if inputMode == .pencil {
                let recognised = await sketch.recognisedText()
                if !recognised.isEmpty { sketchText = recognised }
                answer = sketchText
                if sketch.isEmpty {
                    inputNotice = "I can't see an answer yet. Write or draw it on the page, then tap Done."
                    return
                }
                if answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    inputNotice = "I couldn't read your handwriting. Try writing a little larger and clearer, or use Type."
                    return
                }
            } else {
                answer = typedText
            }
            let text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
            // Topics the engine does not grade have no re-prompt of their own
            if !feedback.isEngineTopic(topic), text.split(whereSeparator: \.isWhitespace).count < 3 {
                inputNotice = text.isEmpty ? "I can't see an answer yet. Type a few sentences, then tap Done." : "Can you say a bit more? Add a few more sentences, then tap Done."
                return
            }
            explainSeconds = explainBanked + max(0, Int(Date().timeIntervalSince(explainStartedAt)))
            transcriptionText = text
            feedback.evaluate(text, topic: topic, confidence: nil)
            if feedback.engineTopicActive, let notice = notice(for: feedback.machine.state) {
                inputNotice = notice
                isEvaluating = false
                return
            }
            isEvaluating = feedback.isEvaluating
            if let state = engineState, activeInputMode == nil {
                switch state {
                case .reprompt, .offTopic, .blocked:
                    withAnimation(AppMotionSystem.fluidSpring) { isActivelyExplaining = false }
                default: break
                }
            }
        }
    }

    /// The radio box's line when the engine asks for a better answer; nil when the answer is being graded.
    private func notice(for state: AttemptState) -> String? {
        let writing = inputMode == .pencil
        switch state {
        case .reprompt(let reason, _):
            switch reason {
            case .empty:
                return writing ? "I can't see an answer yet. Write or draw it on the page, then tap Done." : "I can't see an answer yet. Type a few sentences, then tap Done."
            case .tooShort:
                return "Can you say a bit more? Add a few more sentences, then tap Done."
            case .unintelligible:
                return writing ? "I couldn't read that. Try writing a little larger and clearer." : "I couldn't make that out. Check it and try again."
            case .dontKnow:
                return feedback.radioPrompt.replacingOccurrences(of: " You can also type your answer.", with: "")
            }
        case .offTopic, .blocked:
            return feedback.radioPrompt
        default:
            return nil
        }
    }

    // MARK: - Audio Speech Replay (Figma 1057:1560 Play Button)
    private func playTranscriptionAudio() {
        let textToSpeak = transcriptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Radio check. Please explain \(activeTopicTitle)."
            : transcriptionText
        if speechSynthesizer.isSpeaking {
            VoiceEngineService.silence(speechSynthesizer)
        } else {
            let utterance = AVSpeechUtterance(string: textToSpeak)
            VoiceEngineService.configure(utterance)
            VoiceEngineService.speakWithSession(utterance, on: speechSynthesizer)
        }
    }
}

// MARK: - Radio Equalizer Waveform View (Live 60fps Animation - Figma 1057:1533, 1057:6056)
struct RadioEqualizerWaveformView: View {
    var isRecording: Bool
    /// The bars move only while someone is speaking or recording; otherwise the timeline is paused and costs nothing.
    var isActive: Bool = true
    
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !isActive)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<12, id: \.self) { i in
                    let speed = isRecording ? 6.5 : 2.2
                    let base = isRecording ? 16.0 : 8.0
                    let amp = isRecording ? 12.0 : 4.0
                    let w1 = sin(t * speed + Double(i) * 0.85)
                    let w2 = cos(t * (speed * 0.7) + Double(i) * 1.35)
                    let h = max(4.0, min(34.0, base + (w1 + w2) * 0.5 * amp))
                    
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color(red: 233/255, green: 30/255, blue: 30/255).opacity(isRecording ? 0.95 : 0.60))
                        .frame(maxWidth: .infinity)
                        .frame(height: CGFloat(h))
                }
            }
            .frame(height: 36, alignment: .center)
        }
    }
}

// MARK: - Pulsing Mic Ring (Figma 1057:6056)
struct PulsingMicRing: View {
    var isRecording: Bool
    @State private var isPulsing: Bool = false
    @Environment(\.appReduceMotion) private var reduceMotion
    
    var body: some View {
        Circle()
            .stroke(Color(red: 233/255, green: 30/255, blue: 30/255).opacity(isRecording ? 0.50 : 0.0), lineWidth: 3)
            // HIG Motion: with Reduce Motion on, the repeating pulse is replaced by a still ring (recording still shows)
            .scaleEffect(isPulsing && !reduceMotion ? 1.35 : 1.0)
            .opacity(isPulsing && !reduceMotion ? 0.0 : 0.8)
            // The repeating pulse runs only while recording
            .animation(isPulsing && !reduceMotion ? .easeOut(duration: 1.2).repeatForever(autoreverses: false) : .default, value: isPulsing)
            .onChange(of: isRecording, initial: true) { _, recording in isPulsing = recording }
    }
}


/// What the debrief screens read from an attempt, filled from the engine's report.
struct StudioDebrief {
    var score: Int
    var passedIB: Bool
    var passedParakh: Bool
    var feynmanGap: String
    var nextGuidingQuestion: String
}

/// The coin balance, next to Settings in the corner of the Explain tab.
/// The coin counter over the Explain screen: the shared badge, as tall as the settings button next to it (44 pt, the minimum touch target).
struct CoinCounter: View {
    let count: Int
    var height: CGFloat = 48
    var body: some View {
        CoinBadge(count: count, inToolbar: false, height: height)
    }
}


/// The radio card's line: takes the height of its text and no more, and scrolls when it cannot have that much.
private struct RadioLine<Content: View>: View {
    let maxHeight: CGFloat
    @ViewBuilder let content: Content
    @State private var textHeight: CGFloat = 24

    var body: some View {
        ScrollView(.vertical) {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 8)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { textHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.visible)
        .scrollIndicatorsFlash(trigger: textHeight)
        .frame(maxHeight: min(textHeight, maxHeight))
    }
}

/// A note on the Freeform-style canvas: starts in its corner and can be dragged anywhere.
private struct FreeformNote<Content: View>: View {
    let alignment: Alignment
    @ViewBuilder let content: Content
    @State private var offset: CGSize = .zero
    @GestureState private var drag: CGSize = .zero

    var body: some View {
        content
            .padding(20)
            .offset(x: offset.width + drag.width, y: offset.height + drag.height)
            .gesture(
                DragGesture()
                    .updating($drag) { value, state, _ in state = value.translation }
                    .onEnded { value in offset.width += value.translation.width; offset.height += value.translation.height }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }
}


private extension View {
    /// No soft blur under the navigation bar.
    func hideTopScrollEdgeEffect() -> some View { scrollEdgeEffectHidden(true, for: .top) }
}
