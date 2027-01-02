//
//  MainTabView.swift
//  App shell, matching the Figma flow: Super License onboarding, then a four-tab shell
//  (Home, Timer, Explain, Flashcards) with the start lights, live cockpit HUD and congratulations
//  screens layered over it.
//
//  Owns the single FeedbackViewModel, so the v4.0 engine state drives the Explain tab.
//

import SwiftUI
import Combine
import UserNotifications
import SwiftData

struct MainTabView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.appReduceMotion) private var reduceMotion
    @Environment(\.litmusCanvasWidth) private var canvasWidth
    @Environment(\.launchSplashVisible) private var splashVisible
    @StateObject private var feedback = FeedbackViewModel(transport: LitmusApp.transport)
    @AppStorage("hasCompletedSuperLicenseOnboarding") private var hasCompletedOnboarding = false

    // Navigation
    @State private var selectedTab: AppNavigationTab = .home
    /// First launch: onboarding is the first screen, already in place under the launch animation, so the dashboard never shows and nothing slides up
    @State private var showOnboarding = !UserDefaults.standard.bool(forKey: "hasCompletedSuperLicenseOnboarding")

    // Learner: saved on the device, so the name given in onboarding is used everywhere, every launch
    @AppStorage("learner_name") private var learnerName = ""
    @AppStorage("learner_grade") private var learnerGrade = "Grade 10"
    @AppStorage("learner_nationality") private var learnerNationality = "India"
    @AppStorage("learner_curriculum") private var learnerCurriculum = "NCERT"
    @AppStorage("learner_daily_goal_minutes") private var dailyGoalMinutes = 120
    @ObservedObject private var progress = StudyProgressManager.shared
    @ObservedObject private var catalog = CurriculumCatalog.shared
    @State private var studentCountry: StudentCountry = .india

    // Study session (the lap): one source of truth for the Timer tab, the cockpit HUD and the clock
    @State private var customTopicText = ""
    @State private var chosenTopic: NCERTTopic?
    @State private var sessionTopic = NCERTTopic.sampleChapter[0]
    @State private var timerRecommendation: TimerRecommendation?
    @State private var focusMinutes = 15.0
    // Held, not observed: only the cockpit redraws on each tick
    @State private var lapClock = LapClock()
    @State private var isFocusTimerRunning = false
    @State private var isLapActive = false
    /// Checkpoints paid before a restored lap was closed
    @State private var restoredCheckpoints = 0
    @State private var showCongratulations = false
    /// Timer "Change": Home opens the chosen chapter's topic list
    @State private var openTopicsOnHome = false
    @State private var showStartLights = false
    @State private var deckRequest: DeckRequest?
    @Environment(\.scenePhase) private var scenePhase
    @State private var finishScheduled = false
    @State private var lapEndDate: Date?
    @State private var selectedCircuit: Circuit = .litmus
    @State private var selectedTyre: TyreCompound = .soft

    // Explain tab
    @State private var transcription = ""
    @State private var isRecording = false
    @State private var isActivelyExplaining = false
    @State private var showTestButtons = false
    @State private var lapSecondsStudied = 0
    @State private var lapCoinsEarned = 0

    // Alerts
    @State private var showTopicRequired = false
    @State private var showResetLap = false
    @State private var showEndLap = false
    @State private var showSettings = false
    @AppStorage("hasSeenTour") private var hasSeenTour = false
    @ObservedObject private var tourState = CoachTourState.shared
    private var showTour: Bool {
        get { tourState.isShowing }
        nonmutating set { tourState.isShowing = newValue }
    }
    @State private var settingsTabBarHidden = false
    /// The window's top safe-area inset, kept current across rotations (see the corner controls' overlay)
    @State private var topInset: CGFloat = MainTabView.windowTopInset > 0 ? MainTabView.windowTopInset : 59
    @State private var pushedHidesTabBar = false
    /// The tab bar leaves a moment before Settings is pushed, so its large title is in place when the screen arrives
    @State private var showRevise = false
    /// Timer "Change": the chosen chapter's topics, over the Timer
    /// The notification question is on screen, before the first timer's start lights
    @State private var askingBeforeLap = false
    /// Raised to rebuild Explain and Flashcards, so nothing tried during the tour stays open
    @State private var demoReset = 0
    /// A step of the tour is being tried
    @State private var tourTrying = false
    /// The topic sheet the Timer opens, and what a picked topic leads to
    private enum TopicPurpose: String, Identifiable {
        /// The "Choose Topic" pill: stay on the Timer
        case show
        /// Begin was pressed: start that timer
        case begin
        /// Skip timer: go to Explain
        case skip
        var id: String { rawValue }
    }
    @State private var topicChooser: TopicPurpose?
    /// Runs once the topic sheet has closed, so the next screen does not open over it
    @State private var afterTopicChooser: (() -> Void)?
    /// A time picked before Begin asked for a topic stays when the topic arrives
    @State private var holdsPickedTime = false
    /// The topic was just removed on the Timer, so the time picked there stays
    @State private var removedTopic = false
    /// Explanation cycles finished so far; Home watches it and clears what was chosen
    @State private var finishedCycles = 0
    /// The lap that just ended had no topic
    @State private var lapNeedsTopic = false
    /// What was chosen before the tour, put back when it ends
    @State private var beforeTour: (topic: NCERTTopic?, text: String, minutes: Double)?

    private var profile: LearnerUserProfile {
        LearnerUserProfile(
            name: learnerName.isEmpty ? "Driver" : learnerName,
            academicYear: learnerGrade,
            curriculum: learnerCurriculum,
            nationality: learnerNationality
        )
    }

    private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    /// First-time setup. What is answered becomes this learner's profile.
    private func welcomeView(asSheet: Bool) -> some View {
        WelcomeView(
            onGetStarted: { name, avatar, monogramSeed, grade, minutes in
                UserDefaults.standard.set(avatar, forKey: "learner_avatar")
                UserDefaults.standard.set(monogramSeed, forKey: "learner_monogram_color")
                withAnimation(AppMotionSystem.interactiveSpring) {
                    learnerName = name
                    learnerGrade = "Grade \(grade)"
                    learnerNationality = "India"
                    learnerCurriculum = "NCERT"
                    studentCountry = .india
                    dailyGoalMinutes = minutes
                    hasCompletedOnboarding = true
                    showOnboarding = false
                }
                ProfileStore.shared.captureActive()
            },
            onRestored: {
                withAnimation(AppMotionSystem.interactiveSpring) {
                    hasCompletedOnboarding = true
                    showOnboarding = false
                }
            },
            asSheet: asSheet
        )
    }

    /// The end-of-lap screen: the system's sheet on an iPhone (as first-time setup is), a full card on iPad
    private func congratulationsView(asSheet: Bool) -> some View {
        CongratulationsView(
            driverName: profile.name,
            topicTitle: lapNeedsTopic ? "" : sessionTopic.title,
            onMoreTime: {
                // Back to choosing a timer, not back onto the track. A session with no topic offers Home here instead
                withAnimation(AppMotionSystem.fluidPageSpring) {
                    showCongratulations = false
                    lapClock.remaining = Int(focusMinutes * 60)
                    selectedTab = lapNeedsTopic ? .home : .timer
                }
            },
            onStartRadio: {
                // On to the Explain stage
                withAnimation(AppMotionSystem.fluidPageSpring) {
                    showCongratulations = false
                    resetAttempt()
                    selectedTab = .explain
                }
                CoachDemo.send(.timerCompleted)
            },
            asSheet: asSheet,
            needsTopic: lapNeedsTopic,
            grade: studyGrade,
            onTopicChosen: explainAfterTimer
        )
    }

    var body: some View {
        ZStack {
            AppBackground()

            TabView(selection: $selectedTab) {
                Tab(AppNavigationTab.home.shortTitle, systemImage: "house.fill", value: AppNavigationTab.home) {
                    tabScreen(.home)
                        .tint(.white)
                }
                .badge(isFocusTimerRunning ? Text("Live") : nil)

                Tab(AppNavigationTab.timer.shortTitle, systemImage: "timer", value: AppNavigationTab.timer) {
                    tabScreen(.timer)
                        .tint(.white)
                }
                Tab(AppNavigationTab.explain.shortTitle, systemImage: AppNavigationTab.explain.iconName, value: AppNavigationTab.explain) {
                    tabScreen(.explain)
                        .tint(.white)
                }
                .badge(isRecording ? Text("Live") : nil)

                Tab(AppNavigationTab.flashcards.shortTitle, systemImage: AppNavigationTab.flashcards.iconName, value: AppNavigationTab.flashcards) {
                    tabScreen(.flashcards)
                        .tint(.white)
                }
            }
            // The tab bar on top, with no sidebar button
            .tabViewStyle(.tabBarOnly)
            // Gold applies to the tab bar only; each tab's content puts buttons back to their own colour
            .tint(AppTheme.tabAccent)

            // In-race cockpit: full screen, above the tab bar (Figma "Stay on track")
            if isLapActive {
                FocusTimerView(
                    clock: lapClock,
                    focusMinutes: focusMinutes,
                    topicTitle: customTopicText,
                    circuit: selectedCircuit,
                    tyreCompound: selectedTyre,
                    isFocusTimerRunning: $isFocusTimerRunning,
                    onBoxBox: { showEndLap = true },
                    onAddTime: { lapClock.remaining += 300 },
                    onRedFlag: { showResetLap = true },
                    onFinishLap: finishLapSoon,
                    onFinishedLearning: {
                        // Finish was confirmed: save the session and go to Explain, with no congratulations screen. With no
                        // topic there is nothing to explain, so the learner is simply back on the Timer
                        finishLap(celebrate: false)
                        if lapNeedsTopic {
                            lapClock.remaining = lapTotalSeconds
                            selectedTab = .timer
                        } else {
                            withAnimation(AppMotionSystem.fluidPageSpring) {
                                resetAttempt()
                                selectedTab = .explain
                            }
                        }
                        CoachDemo.send(.timerCompleted)
                    }
                )
                .coversScreenForVoiceOver()
                // Arrives with a fade over the start lights, which stay under it until it is fully there
                .screenChangeTransition(fadesIn: true)
                .zIndex(200)
                .ignoresSafeArea()
            }

            // The start lights run between choosing the timer and the lap; the clock starts when the fifth one is on
            if showStartLights {
                StartLightsView(topic: customTopicText) { startLap() }
                    // The whole display on an iPad, like the timer that follows
                    .ignoresSafeArea(edges: isPhone ? [] : .all)
                    .coversScreenForVoiceOver()
                    // Fades in; on leaving it is simply removed once the timer screen is fully opaque above it
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
                    .zIndex(190)
            }

            if showCongratulations && !isPhone {
                congratulationsView(asSheet: false)
                .coversScreenForVoiceOver()
                .screenChangeTransition()
                .zIndex(250)
                .ignoresSafeArea()
            }

            CoachTourOverlayHost(
                onStep: { tab in coachMove(to: tab) },
                onTrying: { tourTrying = $0 },
                onFinish: {
                    hasSeenTour = true
                    endDemo()
                    tourTrying = false
                    withAnimation(.smooth(duration: 0.3)) { CoachTourState.shared.isShowing = false }
                    withAnimation(AppMotionSystem.fluidPageSpring) { selectedTab = .home }
                }
            )
            .zIndex(300)
        }
        // The Duo is never scaled, and its safe width leaves out the side bar: capping to it left a black band down one edge
        // until the bar had gone for first-time setup
        .frame(maxWidth: DeviceKind.isDuo ? nil : canvasWidth)
        .background(AppTheme.trackAsphalt.ignoresSafeArea())
        .tint(.white)
        .preferredColorScheme(.dark)
        // The tour is a demo: what is tried in it works, and none of it is saved
        .onChange(of: tourState.isShowing) { _, running in
            CoachDemo.isRunning = running
            if running { beforeTour = (chosenTopic, customTopicText, focusMinutes) }
            feedback.modelContext = running ? nil : modelContext
        }
        // The tour: starts immediately once first-time setup finishes, or when Settings asks for it
        .task(id: showOnboarding) {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-tourStep") {
                hasCompletedOnboarding = true
                if showOnboarding {
                    showOnboarding = false
                    return
                }
                await Task.yield()
                showTour = true
                return
            }
            #endif
            guard !showOnboarding, hasCompletedOnboarding, !hasSeenTour else { return }
            await Task.yield()
            guard !Task.isCancelled, !showOnboarding else { return }
            withAnimation(.smooth(duration: 0.3)) { showTour = true }
        }
        .onChange(of: selectedTab) { _, tab in
            if showTour { CoachDemo.send(.enteredTab(tab)) }
        }
        // Actionable: the button takes them to where a topic is chosen
        .alert("Choose a Study Topic", isPresented: $showTopicRequired) {
            Button("Cancel", role: .cancel) {}
            Button("Choose Topic") { withAnimation(AppMotionSystem.fluidPageSpring) { selectedTab = .home } }
                .keyboardShortcut(.defaultAction)
        } message: {
            Text("Pick a chapter and topic before you start a session.")
        }
        // The learner chose Reset and End themselves, so these buttons are not styled destructive (HIG)
        .alert("Reset this session?", isPresented: $showResetLap) {
            Button("Cancel", role: .cancel) {}
            Button("Reset") { abortLap() }
        } message: {
            Text("The timer starts over, and the time so far is not added to your daily goal.")
        }
        .alert("End this session early?", isPresented: $showEndLap) {
            Button("Cancel", role: .cancel) {}
            Button("End Session") {
                recordStudiedTime()
                abortLap()
                WidgetSync.refresh(fallback: sessionTopic)
                CoachDemo.send(.timerAborted)
            }
        } message: {
            Text(lapElapsedSeconds >= Self.shortestStudy
                 ? "The time you studied still counts toward your daily goal."
                 : "Under a minute is not added to your daily goal.")
        }
        .fullScreenCover(isPresented: $showRevise) {
            ReviseView(cards: FlashcardLibrary.cards(for: sessionTopic), coins: progress.coins) {
                showRevise = false
                // The tour goes on to the flashcards; otherwise this ends the cycle, back on Home
                if showTour {
                    resetAttempt()
                    withAnimation(reduceMotion ? nil : AppMotionSystem.fluidPageSpring) { selectedTab = .flashcards }
                } else {
                    withAnimation(reduceMotion ? nil : AppMotionSystem.fluidPageSpring) { finishCycle() }
                }
            }
        }
        // First-time setup covers the whole app; the dashboard never shows behind it. An iPhone uses the system's own
        // sheet over a plain backdrop, an iPad its own card
        .overlay {
            if showOnboarding {
                if isPhone {
                    AppBackground()
                        .ignoresSafeArea()
                        .transition(.opacity)
                } else {
                    welcomeView(asSheet: false)
                        .ignoresSafeArea(.keyboard)
                        .transition(.opacity)
                        .accessibilityAddTraits(.isModal)
                }
            }
        }
        // Held until the launch animation is gone: a sheet would otherwise rise over it
        .sheet(isPresented: Binding(get: { showOnboarding && isPhone && !splashVisible }, set: { _ in })) {
            welcomeView(asSheet: true)
        }
        .sheet(isPresented: Binding(get: { showCongratulations && isPhone }, set: { _ in })) {
            congratulationsView(asSheet: true)
        }
        .sheet(item: $topicChooser, onDismiss: {
            let next = afterTopicChooser
            afterTopicChooser = nil
            next?()
        }) { purpose in
            TopicChooserSheet(grade: studyGrade,
                              current: hasTopic ? (chosenTopic ?? sessionTopic) : nil,
                              onChoose: { chose($0, for: purpose) },
                              onClose: { topicChooser = nil })
                .presentationSizing(.page)
                .presentationCornerRadius(36)
        }
        .onReceive(NotificationCenter.default.publisher(for: .litmusReplayTour)) { _ in
            showSettings = false
            settingsTabBarHidden = false
            Task { @MainActor in
                await Task.yield()
                selectedTab = .home
                withAnimation(.smooth(duration: 0.3)) { showTour = true }
            }
        }
        .task {
            feedback.modelContext = modelContext
            restoreStrictLap()
            WidgetSync.refresh(fallback: sessionTopic)
        }
        .task(id: "\(customTopicText)|\(catalog.isLoaded)") { updateSessionTopic() }
        // A new daily goal changes whether today has its flame
        .onChange(of: dailyGoalMinutes) { _, _ in
            StudyProgressManager.shared.dailyGoalChanged()
            WidgetSync.refresh(fallback: sessionTopic)
        }
        // Reset App returns here: first-time setup begins again
        .onChange(of: hasCompletedOnboarding) { _, done in
            if !done { withAnimation(.smooth(duration: 0.4)) { showOnboarding = true } }
        }
        // The widgets follow the app: refreshed when it opens or leaves, and when a session or explanation ends
        .onChange(of: scenePhase) { _, phase in
            guard phase != .inactive else { return }
            StudyProgressManager.shared.refreshWeek()
            WidgetSync.refresh(fallback: sessionTopic)
            if phase == .background {
                // Leaving the app: the reminders are written again for what the student has done
                Task { await NotificationManager.shared.syncProgressReminders() }
            } else {
                // Back in front: what was delivered is old, and the icon carries no badge
                NotificationManager.shared.appBecameActive()
            }
        }
        .onOpenURL { url in
            // The Revise widget and the revise reminders open the deck of a chapter
            if let request = LitmusShared.deckRequest(from: url) {
                deckRequest = DeckRequest(chapter: request.chapter, subject: request.subject)
                selectedTab = .flashcards
            } else if url.scheme == "litmus", url.host == "revise" {
                selectedTab = .flashcards
            } else if url.scheme == "litmus", url.host == "explain" {
                // A notification asked to explain: the same step as Start on the Congratulations sheet
                withAnimation(AppMotionSystem.fluidPageSpring) {
                    showCongratulations = false
                    resetAttempt()
                    selectedTab = .explain
                }
            } else if url.scheme == "litmus", url.host == "timer" {
                withAnimation(AppMotionSystem.fluidPageSpring) { selectedTab = .timer }
            }
        }
        .onChange(of: sessionTopic.id) { _, _ in
            guard !isLapActive, !showStartLights else { return }
            refreshRecommendation(keepingTime: holdsPickedTime)
            holdsPickedTime = false
        }
        .task(id: isFocusTimerRunning) { await runClock() }
        .onChange(of: isFocusTimerRunning) { _, running in
            // The widget shows Paused, or runs again from the time that is left
            guard isLapActive else { return }
            LiveActivityManager.shared.updateLapProgress(remainingSeconds: lapClock.remaining, totalMinutes: focusMinutes, isPaused: !running, topicTitle: lapTitle)
            // App Blocking follows the clock too, so a long pause is not unblocked at the old end time
            if !showTour, !AppBlocker.shared.isStrictLockActive {
                AppBlocker.shared.startBlocking(for: running ? Double(lapClock.remaining) : nil)
            }
            // The "timer finished" notification follows the clock: gone while paused, set again for the time left on resume
            if running {
                let topic = customTopicText, left = Double(lapClock.remaining)
                Task { await NotificationManager.shared.scheduleTimerFinished(topic: topic, after: left, totalMinutes: Int(focusMinutes)) }
            } else {
                NotificationManager.shared.cancelTimerFinished()
            }
        }
    }

    /// "Grade 10" in the profile is "Class 10" in the curriculum.
    private var studyGrade: String {
        let digits = profile.academicYear.filter(\.isNumber)
        return CurriculumCatalog.shared.grades.contains("Class \(digits)") ? "Class \(digits)" : "Class 10"
    }

    // MARK: - Tabs

    @ViewBuilder
    private func tabScreen(_ tab: AppNavigationTab) -> some View {
        NavigationStack {
            Group {
                switch tab {
                case .explain:
                    if customTopicText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        // Nothing chosen: without this the first topic of the curriculum was used silently, and the
                        // student's answer was graded against a topic they never picked
                        ZStack {
                            AppBackground()
                            ContentUnavailableView {
                                Label("Choose a topic first", systemImage: "book.closed")
                            } description: {
                                Text("Pick a chapter and a topic on Home, then explain it here.")
                            } actions: {
                                Button("Choose Topic") {
                                    openTopicsOnHome = true
                                    withAnimation(AppMotionSystem.fluidPageSpring) { selectedTab = .home }
                                }
                                .litmusProminentGlassButton()
                                .buttonBorderShape(.capsule)
                                .controlSize(.large)
                            }
                        }
                    } else {
                    ExplainView(
                        customTopicText: sessionTopic.title,
                        feedback: feedback,
                        topic: sessionTopic,
                        driverName: $learnerName,
                        studentCountry: $studentCountry,
                        transcriptionText: $transcription,
                        isRecording: $isRecording,
                        isActivelyExplaining: $isActivelyExplaining,
                        showTestButtons: $showTestButtons,
                        coins: progress.coins,
                        // Hints cost nothing during the tour's demo
                        spendCoins: { showTour ? true : progress.spend($0) },
                        coinsEarned: lapCoinsEarned,
                        studySeconds: lapSecondsStudied,
                        isTabActive: selectedTab == .explain,
                        onExplanationResult: { passed, note in
                            guard !showTour else { return }
                            if !passed { progress.leaveSessionOpen(topic: sessionTopic.title, chapter: sessionTopic.chapter, subject: sessionTopic.subject, focusDone: true) }
                            progress.noteExplanationResult(topic: sessionTopic.title, reviewNote: passed ? nil : (note ?? "revisit this topic"))
                            // A gap in the explanation can earn a quiet concept review; the progress save updates it
                        },
                        onSessionSummary: { seconds in
                            guard !showTour else { return }
                            progress.recordExplanation(seconds: seconds, topic: sessionTopic.title, chapter: sessionTopic.chapter, subject: sessionTopic.subject)
                        },
                        onDone: {
                            withAnimation(AppMotionSystem.interactiveSpring) { finishCycle() }
                        },
                        onReset: {
                            withAnimation(AppMotionSystem.interactiveSpring) {
                                resetAttempt()
                                selectedTab = .home
                            }
                        },
                        onNavigateToRevise: { showRevise = true }
                    )
                    .id(demoReset)
                    }
                case .flashcards:
                    FlashcardsView(grade: studyGrade, request: $deckRequest, coins: progress.coins, topic: hasTopic ? sessionTopic : nil)
                        .id(demoReset)
                        // The same soft top edge as Home's page, so decks fade under the floating tab bar
                        .litmusSoftScrollEdge(for: .top)
                default:
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 20) {
                            if tab == .home {
                                HomeView(
                                    customTopicText: $customTopicText,
                                    chosenTopic: $chosenTopic,
                                    studentCountry: $studentCountry,
                                    activeProfile: profile,
                                    onStartLap: {
                                        if customTopicText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                            showTopicRequired = true
                                        } else {
                                            applyRecommendedTimer()
                                            withAnimation(AppMotionSystem.fluidPageSpring) { selectedTab = .timer }
                                        }
                                    },
                                    onNavigateToRevise: { chapter, subject in
                                        deckRequest = DeckRequest(chapter: chapter, subject: subject)
                                        withAnimation(AppMotionSystem.fluidPageSpring) { selectedTab = .flashcards }
                                    },
                                    openTopicsRequest: $openTopicsOnHome,
                                    finishedCycles: finishedCycles,
                                    onContinueExplain: {
                                        updateSessionTopic()
                                        resetAttempt()
                                        withAnimation(AppMotionSystem.fluidPageSpring) { selectedTab = .explain }
                                    }
                                )
                            } else {
                                TimerSetupView(
                                    selectedCircuit: $selectedCircuit,
                                    focusMinutes: $focusMinutes,
                                    selectedTyre: $selectedTyre,
                                    // A topic is optional here: the timer runs on its own too
                                    onLightsOut: { beginLap() },
                                    onSkipTimer: {
                                        // There is nothing to explain without a topic, so it is asked for first
                                        if hasTopic { skipToExplain() } else { topicChooser = .skip }
                                    },
                                    // The advice comes from the topic's own content, so with none chosen there is none to give. The
                                    // session holds a placeholder topic until then, and its advice read as the learner's
                                    recommendation: customTopicText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : timerRecommendation,
                                    // Only a topic the learner has actually chosen; none chosen shows no "Studying" pill
                                    topicTitle: customTopicText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : sessionTopic.title,
                                    onChooseTopic: { topicChooser = .show },
                                    onRemoveTopic: { removeTopic() },
                                    onChooseTopicToBegin: hasTopic ? nil : { topicChooser = .begin }
                                )
                                // At least the visible height, never exactly it: with the custom wheel open the page is taller
                                // than the screen, so it grows and scrolls (Begin can be brought above the tab bar) instead of
                                // being squeezed into a fixed frame that pushed its top under the status bar and its buttons
                                // behind the tab bar
                                .modifier(MinimumVisibleHeight(reserved: 120))
                            }
                        }
                        .padding(.horizontal, horizontalSizeClass == .regular ? 24 : 16)
                        .padding(.vertical, 16)
                    }
                    // The tab bar and the corner buttons float over the page, so the top edge fades into them
                    .litmusSoftScrollEdge(for: .top)
                    // The tour starts every tab's page afresh at each step, so a sheet or a scrolled page from trying a step is gone
                    // on coming back (a deck and the typing page close themselves, see closeDemoScreens). The page and not the stack around it:
                    // a stack made anew under a visible tab bar is not given the bar's space, and the page slid up under the bar
                    .id(demoReset)
                }
            }
            .background { AppBackground() }
            // The keyboard (a text field in Settings, or the Home search) must not squeeze the page behind it. Only Explain,
            // where the student types an answer, lets the keyboard move its layout.
            .ignoresSafeArea(tab == .explain ? [] : .keyboard, edges: .bottom)
            // The tab bar steps away while the student is explaining (the back button on that screen leaves it) and while
            // Settings is open. It is hidden here, at the root, so it goes in the same moment the push starts.
            .toolbarVisibility(showSettings || settingsTabBarHidden || pushedHidesTabBar || tourTrying || (tab == .explain && isActivelyExplaining) ? .hidden : .visible, for: .tabBar)
            // No tab has a bar title: Study Deck carries its large heading inside the page, so it scrolls away instead of
            // collapsing into a small title under the tab bar
            .navigationTitle("")
            .navigationBarTitleDisplayMode(showSettings ? .large : .inline)
            // Hidden under Settings too, so its large title arrives with its own bar instead of growing out of this one
            // On an iPad the Timer hides its empty bar too: left visible, iPadOS first reserved a row for it under the tab bar and
            // then merged the two, so the card slid up as the Timer opened, and sometimes stayed low when the two never merged.
            // Only the Timer: on a page that hides the tab bar for a while (a deck does), iPadOS gives the tab bar's space back
            // through the navigation bar, and without one the page came back under the tab bar
            .toolbarVisibility(showSettings || usesControlsBar || (tab == .timer && (UIDevice.current.userInterfaceIdiom == .pad || (isPhoneLandscape && !DeviceKind.isDuo))) ? .hidden : .visible, for: .navigationBar)
            // The profile picture and Settings, a little way down from the top edge. They are drawn over the tab's content (not
            // in the navigation bar, whose items are rebuilt each time a screen is pushed and popped, which made them flicker).
            // Liquid Glass is around Settings alone.
            // On an iPhone the scrolling pages (Home, Study Deck) carry these controls in a safe-area bar, which is what
            // makes the system's scroll edge effect fade the page under them (Apple: custom bars with controls over
            // scrolling content register the effect with safeAreaBar). Other screens keep them floating.
            // The page also fades out under the floating tab bar, upright and sideways
            .litmusBottomFadeBar(enabled: usesControlsBar || (isPhone && !DeviceKind.isDuo && selectedTab == .timer), height: isPhoneLandscape ? 60 : 24)
            .litmusTopControlsBar(enabled: usesControlsBar) {
                if isPhoneLandscape {
                    // Sideways the controls stand further out than the safe area, where a bar takes no touches: the bar only
                    // keeps their height free, and they float over it (below)
                    Color.clear.frame(height: Self.sidewaysTop + controlSize + 2)
                } else {
                    cornerControls
                        .padding(.top, 4)
                        .padding(.bottom, 8)
                        .padding(.trailing, 20)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .toolbar {
                if DeviceKind.isDuo && !showSettings {
                    duoCornerControls
                }
            }
            .overlay(alignment: .topTrailing) {
                if (!usesControlsBar || isPhoneLandscape) && !DeviceKind.isDuo {
                    cornerControls
                        // On an iPhone the controls sit below the status bar and the Dynamic Island, inside the safe area
                        // (HIG: keep controls clear of the island); on iPad, which shows no status bar, they float beside the tab bar
                        // Sideways there is no top inset: known at once, so the controls turn with the screen instead of moving after it
                        .padding(.top, isPhone ? (isPhoneLandscape ? Self.sidewaysTop : topInset + 4) : 24)
                        .padding(.trailing, isPhone ? (isPhoneLandscape ? SystemBarMargin.sideways : 20) : 24)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .ignoresSafeArea(edges: isPhoneLandscape ? [.top, .trailing] : .top)
                        // The upright inset is read again after each size change, once the window has settled. The 0 of
                        // landscape is not stored, so turning back finds the controls already in place
                        .onGeometryChange(for: CGSize.self) { $0.size } action: { _ in
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(400))
                                let nextInset = Self.windowTopInset
                                if nextInset >= 1, abs(nextInset - topInset) >= 1 { topInset = nextInset }
                            }
                        }
                }
            }
            // Settings is pushed on the tab's NavigationStack: the system back button, and the "Settings" navigation title
            .onChange(of: showSettings) { _, open in if !open { settingsTabBarHidden = false } }
            .navigationDestination(isPresented: $showSettings) {
                SettingsView(embedded: true)
                    // System back chevron only, no text beside it
                    .minimalBackButton()
            }
        }
        // A pushed screen can ask for the tab bar to step away (the flashcard deck does)
        .onPreferenceChange(HidesTabBarKey.self) { pushedHidesTabBar = $0 }
    }

    /// The profile picture, the coin count and Settings in the top corner
    private var cornerControls: some View {
        HStack(spacing: 12) {
            // Switching profile is a Home screen thing; Settings is on every screen
            if selectedTab == .home { ProfileSwitcherButton(size: controlSize) }
            // Explain spends coins. The tour also shows them on the Timer, to say how they are earned before a timer starts
            if selectedTab == .explain { CoinCounter(count: progress.coins, height: controlSize) }
            settingsButton
        }
        .frame(height: controlSize)
    }

    /// One height for everything in the corner. An iPhone draws the design at 85 %, so 52 there is the 44 pt a button needs
    private var controlSize: CGFloat { isPhone && !DeviceKind.isDuo ? 52 : 44 }
    /// How far from the top edge the corner controls sit on an iPhone on its side: level with the system's Back button.
    /// Explain's radio card starts level with them
    static let sidewaysTop: CGFloat = 20

    /// The same controls on iPhone Duo, as the system's own toolbar items: the system stacks them in its side bar under the
    /// clock and Wi-Fi, or lays them along the top when the Duo is open and upright (HIG, Designing for iPhone Duo)
    @ToolbarContentBuilder private var duoCornerControls: some ToolbarContent {
        if selectedTab == .home {
            // The picture is already a round button, so it goes without the system's glass behind it
            ToolbarItem(placement: .topBarTrailing) { ProfileSwitcherButton(inSideBar: true) }.sharedBackgroundVisibility(.hidden)
        }
        if selectedTab == .explain {
            ToolbarItem(placement: .topBarTrailing) { DuoCoinCount(coins: progress.coins) }
        }
        // Each control keeps its own glass button instead of sharing one capsule with Settings
        if selectedTab == .home || selectedTab == .explain {
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button("Settings", systemImage: "gear") { openSettings() }.tint(.white)
        }
    }

    /// The tab bar goes first, then Settings is pushed, so the page is laid out once and nothing shifts
    private func openSettings() {
        withAnimation(.smooth(duration: 0.25)) { settingsTabBarHidden = true }
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            showSettings = true
        }
    }

    /// Home and Study Deck on an iPhone with iOS 26 or later: the controls sit in a safe-area bar
    private var usesControlsBar: Bool {
        isPhone && !DeviceKind.isDuo && (selectedTab == .home || selectedTab == .flashcards)
    }

    /// An iPhone on its side: wide, but only about 400 points tall
    private var isPhoneLandscape: Bool { isPhone && verticalSizeClass == .compact }

    /// The window's own top safe-area inset (the status bar and the Dynamic Island), not the larger one that includes the
    /// hidden navigation bar, so the corner controls sit just below the island
    private static var windowTopInset: CGFloat {
        let window = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.windows.first(where: \.isKeyWindow) }.first
        return window?.safeAreaInsets.top ?? 59
    }

    /// Settings: the standard gear symbol on a round glass button, 44 pt, the minimum touch target
    private var settingsButton: some View {
        Button {
            openSettings()
        } label: {
            Label("Settings", systemImage: "gear")
                .labelStyle(.iconOnly)
                .font(.system(size: controlSize * 0.46, weight: .medium))
                .frame(width: controlSize, height: controlSize)
        }
        .foregroundStyle(.white)
        // The glass is as large as the button itself, so it lines up with the coins and the picture beside it
        .glassCardButton(in: Circle())
        .contentShape(Circle())
    }

    // MARK: - Changing the topic from the Timer

    // MARK: - Choosing a topic from the Timer

    private var hasTopic: Bool { !customTopicText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    /// What the running timer is called on the Lock Screen
    private var lapTitle: String { hasTopic ? customTopicText : "Focus Session" }

    private func chose(_ topic: NCERTTopic, for purpose: TopicPurpose) {
        if purpose == .begin, topic.id != sessionTopic.id { holdsPickedTime = true }
        switch purpose {
        case .show: take(topic)
        case .begin: take(topic); afterTopicChooser = { beginLap() }
        case .skip: take(topic); afterTopicChooser = { skipToExplain() }
        }
        topicChooser = nil
    }

    private func take(_ topic: NCERTTopic) {
        chosenTopic = topic
        customTopicText = topic.title
        updateSessionTopic()
    }

    /// The x on the Timer: the chosen time stays and the timer runs on its own
    private func removeTopic() {
        removedTopic = true
        chosenTopic = nil
        customTopicText = ""
    }

    /// An explanation is over (Done, Revise then Done, or Leave on its results): back to Home with no topic chosen.
    /// The tour keeps its topic, as its next steps need one
    private func finishCycle() {
        resetAttempt()
        if !showTour {
            removeTopic()
            finishedCycles += 1
        }
        selectedTab = .home
    }

    private func skipToExplain() {
        // A session can start without a timer, so the first one may begin here
        startSession {
            withAnimation(AppMotionSystem.fluidPageSpring) { selectedTab = .explain }
            CoachDemo.send(.timerSkipped)
        }
    }

    /// The timer ran without a topic and one is picked now: the session is saved under it, and Explain opens
    private func explainAfterTimer(_ topic: NCERTTopic) {
        take(topic)
        resetAttempt()
        if !showTour, lapSecondsStudied >= Self.shortestStudy {
            progress.attachTimerSession(seconds: lapSecondsStudied, topic: topic.title, chapter: topic.chapter, subject: topic.subject)
            if lapSecondsStudied * 2 >= lapTotalSeconds {
                progress.leaveSessionOpen(topic: topic.title, chapter: topic.chapter, subject: topic.subject, focusDone: true)
            }
        }
        withAnimation(AppMotionSystem.fluidPageSpring) {
            showCongratulations = false
            selectedTab = .explain
        }
    }

    // MARK: - The tour's demo

    /// The tour moves to a step: whatever was opened while trying the last one is closed first.
    private func coachMove(to tab: AppNavigationTab) {
        let needsReset = selectedTab != tab
            || isLapActive || showStartLights || showCongratulations
            || topicChooser != nil || showRevise || showSettings
            || isActivelyExplaining || isRecording || tourState.explainCanvasActive
        if needsReset { closeDemoScreens() }
        // The timer and the explanation need a topic to demonstrate with
        if tab == .timer || tab == .explain, customTopicText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let catalog = CurriculumCatalog.shared
            let fallback = catalog.chapters(forGrade: studyGrade, subject: "Science").first.flatMap { catalog.topics(forChapter: $0).first }
                ?? NCERTTopic.sampleChapter.first
            if let topic = fallback {
                chosenTopic = topic
                customTopicText = topic.title
                Task { @MainActor in applyRecommendedTimer() }
            }
        }
        if selectedTab != tab { withAnimation(AppMotionSystem.fluidPageSpring) { selectedTab = tab } }
    }

    private func closeDemoScreens() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        if isLapActive || showStartLights || showCongratulations {
            abortLap()
            withAnimation(.smooth(duration: 0.3)) { showStartLights = false; showCongratulations = false }
        }
        afterTopicChooser = nil
        topicChooser = nil
        showRevise = false
        showSettings = false
        settingsTabBarHidden = false
        resetAttempt()
        CoachDemo.closePushedScreens()
        // The pages are made anew once the pushed screens have been taken off; a page replaced first would leave them on the stack
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            demoReset += 1
        }
    }

    private func endDemo() {
        closeDemoScreens()
        if let beforeTour {
            chosenTopic = beforeTour.topic
            customTopicText = beforeTour.text
            focusMinutes = beforeTour.minutes
        }
        beforeTour = nil
    }

    // MARK: - Session state

    /// Matches the chosen topic to a curriculum topic, preferring ones the engine can grade.
    private func updateSessionTopic() {
        if let chosenTopic, chosenTopic.title == customTopicText {
            guard chosenTopic.id != sessionTopic.id else { return }
            sessionTopic = chosenTopic
            resetAttempt()
            feedback.prepare(topic: chosenTopic)
            return
        }
        let wanted = customTopicText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let keepsTime = removedTopic && wanted.isEmpty
        removedTopic = false
        let catalog = CurriculumCatalog.shared
        let all = catalog.allChapters.flatMap { catalog.topics(forChapter: $0) }
        var match: NCERTTopic?
        if !wanted.isEmpty {
            let hits = all.filter { $0.title.lowercased() == wanted }
                + all.filter { $0.title.lowercased().contains(wanted) || wanted.contains($0.title.lowercased()) }
            match = hits.first(where: { feedback.isEngineTopic($0) }) ?? hits.first
                ?? NCERTTopic.sampleChapter.first(where: { $0.title.lowercased().contains(wanted) })
        }
        let next = match ?? all.first(where: { feedback.isEngineTopic($0) }) ?? NCERTTopic.sampleChapter[0]
        guard next.id != sessionTopic.id else { return }
        if keepsTime { holdsPickedTime = true }
        sessionTopic = next
        resetAttempt()
        feedback.prepare(topic: next)
    }

    /// Suggests a timer for the chosen topic and selects it; the student can still pick another.
    private func applyRecommendedTimer() {
        updateSessionTopic()
        refreshRecommendation()
    }

    /// Works out the recommendation for the current topic and selects that timer, unless a lap is running or the time
    /// already picked is to be kept.
    private func refreshRecommendation(keepingTime: Bool = false) {
        let recommendation = TimerAdvisor.recommend(for: sessionTopic)
        timerRecommendation = recommendation
        guard !keepingTime else { return }
        focusMinutes = Double(recommendation.minutes)
        lapClock.remaining = recommendation.minutes * 60
        switch recommendation.minutes {
        case ..<20: selectedTyre = .soft
        case ..<35: selectedTyre = .medium
        case ..<55: selectedTyre = .hard
        case ..<70: selectedTyre = .intermediate
        default: selectedTyre = .wet
        }
    }

    private func resetAttempt() {
        feedback.reset()
        transcription = ""
        isRecording = false
        isActivelyExplaining = false
    }

    /// One second of the lap. The clock runs only while the timer is running.
    private func runClock() async {
        // The time left is worked out from when the timer ends, not counted down tick by tick: if the app goes to the
        // background and comes back, the clock is right at once.
        lapEndDate = nil
        while isFocusTimerRunning, !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            guard isFocusTimerRunning, !Task.isCancelled, isLapActive || lapClock.remaining > 0 else { continue }
            if lapEndDate == nil { lapEndDate = Date().addingTimeInterval(Double(lapClock.remaining)) }
            let left = max(0, Int((lapEndDate!.timeIntervalSinceNow).rounded(.up)))
            guard left != lapClock.remaining else { continue }
            lapClock.remaining = left
            awardCheckpointCoinsIfDue()
            // The widget's car is drawn from the clock whenever the widget redraws: a fresh state every few seconds keeps it close
            if isLapActive && left % 5 == 0 {
                LiveActivityManager.shared.updateLapProgress(remainingSeconds: left, totalMinutes: focusMinutes, isPaused: false, topicTitle: lapTitle)
            }
            if left == 0 && isLapActive { finishLapSoon() }
        }
        lapEndDate = nil
    }

    private var lapTotalSeconds: Int { max(1, Int(focusMinutes * 60)) }
    private var lapElapsedSeconds: Int { max(0, lapTotalSeconds - lapClock.remaining) }
    private var lapReachedHalfway: Bool { lapElapsedSeconds * 2 >= lapTotalSeconds }

    /// Three checkpoints, one coin each: a third of the way, two thirds, and the end of the timer.
    private func awardCheckpointCoinsIfDue() {
        guard isLapActive, !showTour else { return }
        for checkpoint in 1...3 where lapElapsedSeconds * 3 >= lapTotalSeconds * checkpoint && checkpoint > restoredCheckpoints {
            if progress.awardLapCoin("CP\(checkpoint)") {
                lapCoinsEarned += 1
                if var saved = SavedStrictLap.load() { saved.checkpoints = checkpoint; saved.save() }
            }
        }
    }

    /// When the timer runs out, the last coin has a moment to reach the badge before the lap closes.
    private func finishLapSoon() {
        guard isLapActive, !finishScheduled else { return }
        if lapClock.remaining > 0 { finishLap(); return }
        finishScheduled = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.2))
            finishLap()
            finishScheduled = false
        }
    }

    /// Timer "Begin": the start lights run, after the first session's notification question.
    private func beginLap() {
        if showTour { CoachDemo.send(.timerStarted) }
        startSession { runStartLights() }
    }

    /// Starts a session from the Timer, with or without its timer. When it is the learner's first, notifications are
    /// asked about first, and the session starts once that is answered. The tour's demo never asks.
    private func startSession(_ start: @escaping () -> Void) {
        guard !showTour else { start(); return }
        // A second tap while the question is on its way does nothing
        guard !askingBeforeLap else { return }
        askingBeforeLap = true
        Task {
            await StudyReminder.askOnFirstSession()
            askingBeforeLap = false
            start()
        }
    }

    private func runStartLights() {
        progress.startNewLap()
        restoredCheckpoints = 0
        holdsPickedTime = false
        lapCoinsEarned = 0
        lapSecondsStudied = 0
        lapClock.remaining = lapTotalSeconds
        withAnimation(.smooth(duration: 0.4)) { showStartLights = true }
    }

    /// The fifth light is on: the cockpit opens and the timer starts ticking.
    private func startLap() {
        // The timer screen fades in over the lights (they stay under it, so the Timer page never shows through the
        // cross-fade); once it is fully there the lights are taken away without an animation
        withAnimation(.easeInOut(duration: 0.45)) {
            lapClock.remaining = lapTotalSeconds
            isFocusTimerRunning = true
            isLapActive = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) { showStartLights = false }
        }
        // The tour's demo timer blocks no apps, sends nothing and is not remembered
        guard !showTour else { return }
        // Until the topic is explained, Home offers to continue it
        if hasTopic {
            progress.leaveSessionOpen(topic: sessionTopic.title, chapter: sessionTopic.chapter, subject: sessionTopic.subject, focusDone: false)
        }
        // App Blocking: the apps chosen in Settings are shielded while the timer runs
        AppBlocker.shared.startBlocking(for: Double(lapTotalSeconds))
        // A Strict Mode lap is written down, so it comes back if Litmus is closed and opened again
        if AppBlocker.shared.isStrictLockActive {
            SavedStrictLap(endsAt: Date().addingTimeInterval(Double(lapTotalSeconds)), minutes: focusMinutes,
                           title: customTopicText, topic: hasTopic ? sessionTopic : nil, checkpoints: 0).save()
        }
        let topic = customTopicText
        let seconds = Double(lapTotalSeconds)
        Task { await NotificationManager.shared.scheduleTimerFinished(topic: topic, after: seconds, totalMinutes: Int(focusMinutes)) }
        // With Widget Timer on, the timer also runs as a Live Activity on the Lock Screen, with the app in the background
        if UserDefaults.standard.object(forKey: "settings_widget_timer") as? Bool ?? true {
            LiveActivityManager.shared.startLapActivity(topicTitle: lapTitle, subject: hasTopic ? sessionTopic.subject : "", durationMinutes: focusMinutes, tyreCompound: selectedTyre.name)
        }
    }

    /// Shorter than this is a mistaken start, not study
    private static let shortestStudy = 60

    /// The daily goal measures time studied, so a minute or more counts however the timer ends (paused time is not
    /// counted). Coins are the reward for staying with it, and still come only from the lap's checkpoints.
    private func recordStudiedTime() {
        guard !showTour, lapElapsedSeconds >= Self.shortestStudy else { return }
        // With no topic chosen the minutes count, but nothing is filed under the placeholder topic
        progress.recordSession(studiedSeconds: lapElapsedSeconds, topic: hasTopic ? sessionTopic.title : "",
                               chapter: hasTopic ? sessionTopic.chapter : "", subject: hasTopic ? sessionTopic.subject : "")
    }

    /// The session is done (time ran out, or Finish was tapped).
    private func finishLap(celebrate: Bool = true) {
        guard isLapActive else { return }
        lapSecondsStudied = lapElapsedSeconds
        awardCheckpointCoinsIfDue()
        recordStudiedTime()
        lapNeedsTopic = !hasTopic
        if lapReachedHalfway, !showTour, hasTopic {
            progress.leaveSessionOpen(topic: sessionTopic.title, chapter: sessionTopic.chapter, subject: sessionTopic.subject, focusDone: true)
        }
        withAnimation(AppMotionSystem.interactiveSpring) {
            isLapActive = false
            isFocusTimerRunning = false
            showCongratulations = celebrate
        }
        LiveActivityManager.shared.endLapActivity()
        AppBlocker.shared.stopBlocking()
        SavedStrictLap.clear()
        NotificationManager.shared.cancelTimerFinished()
        WidgetSync.refresh(fallback: sessionTopic)
    }

    /// Brings back a Strict Mode lap after Litmus was closed: the cockpit returns with the time that is left, or, if its
    /// time passed meanwhile (within half a day), the lap is finished and counted.
    private func restoreStrictLap() {
        guard !isLapActive, let saved = SavedStrictLap.load() else { return }
        let left = Int(saved.endsAt.timeIntervalSinceNow.rounded(.up))
        // Screen Time access taken away meanwhile: the hold is over, and so is the lap
        guard left > -12 * 3600, left <= 0 || AppBlocker.shared.isStrictLockActive else {
            SavedStrictLap.clear()
            AppBlocker.shared.stopBlocking()
            return
        }
        focusMinutes = saved.minutes
        holdsPickedTime = true
        if let topic = saved.topic {
            chosenTopic = topic
            sessionTopic = topic
            feedback.prepare(topic: topic)
        }
        customTopicText = saved.title
        restoredCheckpoints = saved.checkpoints
        lapClock.remaining = max(0, left)
        isLapActive = true
        guard left > 0 else { finishLap(); return }
        if UserDefaults.standard.object(forKey: "settings_widget_timer") as? Bool ?? true {
            LiveActivityManager.shared.startLapActivity(topicTitle: lapTitle, subject: hasTopic ? sessionTopic.subject : "", durationMinutes: focusMinutes, tyreCompound: selectedTyre.name)
        }
        isFocusTimerRunning = true
    }

    private func abortLap() {
        withAnimation(AppMotionSystem.interactiveSpring) {
            isFocusTimerRunning = false
            isLapActive = false
            lapClock.remaining = lapTotalSeconds
        }
        LiveActivityManager.shared.endLapActivity()
        AppBlocker.shared.stopBlocking()
        SavedStrictLap.clear()
        NotificationManager.shared.cancelTimerFinished()
    }
}

/// What is needed to bring a Strict Mode lap back after Litmus is closed
private struct SavedStrictLap: Codable {
    var endsAt: Date
    var minutes: Double
    var title: String
    var topic: NCERTTopic?
    /// Checkpoint coins already paid, so reopening never pays one twice
    var checkpoints: Int

    private static let key = "dev.bongo.Litmus.StrictLap"
    static func load() -> SavedStrictLap? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(SavedStrictLap.self, from: $0) }
    }
    func save() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key) }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}


/// Makes a page inside a vertical scroll view at least as tall as the visible area (less `reserved`), and taller when its
/// content needs it. `containerRelativeFrame` alone fixes the height, which clips content that does not fit.
private struct MinimumVisibleHeight: ViewModifier {
    let reserved: CGFloat
    func body(content: Content) -> some View {
        ZStack(alignment: .top) {
            Color.clear
                .containerRelativeFrame(.vertical, alignment: .top) { length, _ in max(0, length - reserved) }
            content
        }
    }
}

/// The coin total as a side bar button: the coin over the number, drawn together. The Duo's side bar takes only items
/// that can be pressed, so a press says what coins are for
struct DuoCoinCount: View {
    let coins: Int
    @Environment(\.displayScale) private var displayScale
    @State private var showsNote = false

    var body: some View {
        Button { showsNote = true } label: {
          Label {
            Text("\(coins) coins")
          } icon: {
            Image(uiImage: UIImage.toolbarIcon(
                VStack(spacing: 1) {
                    // The app's own drawn coin, as everywhere else; handed over as a picture so the bar keeps its colours
                    CoinIcon(size: 24)
                    Text("\(coins)")
                        .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(AppTheme.focusGold)
                },
                scale: displayScale))
          }
        }
        .popover(isPresented: $showsNote) {
            Text("\(coins) coins. Finish focus sessions to earn more.")
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
                .padding()
                .frame(maxWidth: 260)
                .presentationCompactAdaptation(.popover)
        }
    }
}
