//
//  LitmusApp.swift
//  Litmus
//
//  Created by user@82 on 24/09/26.
//

import SwiftUI
import TipKit
import SwiftData
import NaturalLanguage

@main
struct LitmusApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @UIApplicationDelegateAdaptor(LitmusAppDelegate.self) private var appDelegate

    /// One store for the interface and for background work.
    static let container: ModelContainer = {
        do {
            return try ModelContainer(for: ConceptProgress.self, AttemptRecord.self, ProvisionalRecord.self)
        } catch {
            print("⚠️ Progress store could not be opened (\(error)); using a temporary one for this session.")
            return try! ModelContainer(for: ConceptProgress.self, AttemptRecord.self, ProvisionalRecord.self,
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        }
    }()

    /// Each profile after the first keeps its own progress store, so two learners never share answers or mastery.
    @MainActor private static var profileContainers: [String: ModelContainer] = [:]

    @MainActor static func container(for storageKey: String) -> ModelContainer {
        if storageKey.isEmpty { return container }
        if let existing = profileContainers[storageKey] { return existing }
        let schema = Schema([ConceptProgress.self, AttemptRecord.self, ProvisionalRecord.self])
        let made: ModelContainer
        do {
            made = try ModelContainer(for: schema, configurations: ModelConfiguration(storageKey, schema: schema))
        } catch {
            print("⚠️ Profile store could not be opened (\(error)); using a temporary one for this session.")
            made = try! ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        }
        profileContainers[storageKey] = made
        return made
    }

    /// Reset App: every learner's answers and mastery are removed, from the main store and from each profile's own.
    @MainActor static func eraseAllStudyData() {
        var stores = [container]
        stores.append(contentsOf: profileContainers.values)
        stores.forEach(erase)
    }

    /// Delete Profile: one learner's answers and mastery are removed. The other learners' stores are not opened.
    @MainActor static func eraseStudyData(for storageKey: String) { erase(container(for: storageKey)) }

    /// Saved answers older than 30 days are removed from every learner's store, not only the one in use.
    @MainActor static func pruneExpiredAnswers() {
        for profile in ProfileStore.shared.profiles {
            ProvisionalMaintenance.pruneExpired(in: container(for: profile.storageKey).mainContext)
        }
    }

    /// Delete My Study History: one learner's saved answers are removed. Mastery stays, and so do the other learners' answers.
    @MainActor static func eraseSavedAnswers(for storageKey: String) {
        ProvisionalMaintenance.deleteAll(in: container(for: storageKey).mainContext)
    }

    @MainActor private static func erase(_ store: ModelContainer) {
        let context = ModelContext(store)
        try? context.delete(model: ConceptProgress.self)
        try? context.delete(model: AttemptRecord.self)
        try? context.delete(model: ProvisionalRecord.self)
        try? context.save()
    }

    @StateObject private var profiles = ProfileStore.shared

    /// The on-device model; keyword grading on a device without Apple Intelligence.
    static let transport: any ModelTransport = makeDefaultModelTransport()

    init() {
        // Tips are loaded once, before any screen that shows one
        // Not a pile of hints at once: one new tip a day
        try? Tips.configure([.displayFrequency(.daily)])
        AppMaintenance.registerBackgroundTask(container: Self.container, transport: Self.transport)
        // Grading reads word classes and names from the system's language data; ask for it before the first answer is graded
        for scheme in [NLTagScheme.lexicalClass, .nameType, .lemma] {
            NLTagger.requestAssets(for: .english, tagScheme: scheme) { _, _ in }
        }
        // An ordinary lap does not survive the app being closed, so a shield left behind by one is lifted at launch
        // (a Strict Mode lap's shield stays until its time, and MainTabView brings the lap back)
        ScreenTimeManager.shared.reconcileShield(coldLaunch: true)
        // Likewise a timer's Live Activity: with the lap gone, one still counting on the Lock Screen is a leftover
        Task { @MainActor in LiveActivityManager.shared.endFocusActivity() }
        // Progress is kept in the learner's private iCloud, so it survives deleting the app (does nothing without iCloud)
        Task { @MainActor in CloudBackup.shared.start() }
    }

    var body: some Scene {
        WindowGroup {
            // The shell stays put; only the dashboard is rebuilt for another learner (see LaunchScene)
            Group {
                #if DEBUG
                if let grade = ClassTest.requestedClass { ClassTestView(grade: grade) } else { ContentView() }
                #else
                ContentView()
                #endif
            }
            // An iPad shows no status bar (see hidesStatusBarOnPad). Its home indicator fades away too.
            .hidesStatusBarOnPad()
            .persistentSystemOverlays(UIDevice.current.userInterfaceIdiom == .pad ? .hidden : .automatic)
        }
        .onChange(of: scenePhase) { _, phase in
            let active = Self.container(for: profiles.activeStorageKey)
            switch phase {
            case .active:
                NotificationManager.shared.appBecameActive()
                ScreenTimeManager.shared.reconcileShield(coldLaunch: false)
                Task { await PushRegistration.registerIfAuthorized() }
                if LaunchContainer.splashShown || ProcessInfo.processInfo.arguments.contains("-skipSplash") {
                    Task {
                        Self.pruneExpiredAnswers()
                        await AppMaintenance.shared.run(container: active, transport: Self.transport)
                    }
                }
            case .background:
                CloudBackup.shared.backUpNow()
                AppMaintenance.scheduleBackgroundTask(container: active)
            default:
                break
            }
        }
    }
}


/// The dashboard, with the launch animation on top of it until it has played. The dashboard settles in
/// from slightly behind as the animation zooms away, so the animation seems to open onto it.
struct LaunchContainer: View {
    /// The animation plays once per launch, not again when the learner is switched.
    @MainActor static var splashShown = false

    /// Changes when the app is reset, so the whole scene is built again exactly as on a first launch.
    @State private var sceneID = UUID()

    var body: some View {
        LaunchScene()
            .id(sceneID)
            .onReceive(NotificationCenter.default.publisher(for: .litmusDidReset)) { _ in
                LaunchContainer.splashShown = false
                sceneID = UUID()
            }
    }
}

extension Notification.Name {
    /// Posted when Reset App has erased everything.
    static let litmusDidReset = Notification.Name("litmusDidReset")
}

private struct LaunchScene: View {
    @State private var showSplash = !LaunchContainer.splashShown && !ProcessInfo.processInfo.arguments.contains("-skipSplash")
    /// The dashboard is built only once the animation has fully appeared: building it takes the main thread for a
    /// while on a device, and the animation would otherwise be skipped past while it waited. With no animation (iPadOS built
    /// the window again while the app was in memory) it still waits for the first frame: built inside that frame, the
    /// dashboard did not redraw when a topic was chosen, and the Timer kept saying "No topic chosen".
    @State private var showDashboard = false
    @State private var dashboardReady = false
    /// An iPad opens on plain black for a moment: iPadOS only takes the status bar away once the first frame is drawn, and the
    /// animation's first frame is a slow one, so the bar would stay in sight until it was done.
    @State private var firstFrameDrawn = UIDevice.current.userInterfaceIdiom != .pad
    @ObservedObject private var profiles = ProfileStore.shared

    var body: some View {
        // Text size, Bold Text, Reduce Motion and Haptic Feedback from Settings > Accessibility reach every screen from here
        AccessibilityHost {
        ZStack {
            Color.black.ignoresSafeArea()
            if showDashboard {
                MainTabView()
                    .environment(\.launchSplashVisible, showSplash)
                    // The other learner's own progress store, and a new identity so no state carries over; the old
                    // dashboard fades out as the new one fades in, inside the switch's single animation
                    .modelContainer(LitmusApp.container(for: profiles.activeStorageKey))
                    .id(profiles.activeID)
                    .transition(.opacity)
                    // Ready only after the first layout pass (tab bar, nav bar, video) has settled behind the splash,
                    // so nothing shifts while the splash fades out. No transform on the router: it would animate layout.
                    .task {
                        try? await Task.sleep(for: .seconds(0.15))
                        dashboardReady = true
                    }
            }
            if showSplash, firstFrameDrawn {
                LitmusSplashView(onHold: { showDashboard = true }, dashboardReady: $dashboardReady) {
                    showSplash = false
                    LaunchContainer.splashShown = true
                    let active = LitmusApp.container(for: profiles.activeStorageKey)
                    Task {
                        LitmusApp.pruneExpiredAnswers()
                        await AppMaintenance.shared.run(container: active, transport: LitmusApp.transport)
                    }
                }
                .transition(.opacity.animation(.smooth(duration: 0.35)))
                .zIndex(1)
            }
        }
        .scaledToDevice()
        }
        .task {
            if !firstFrameDrawn {
                try? await Task.sleep(for: .milliseconds(30))
                firstFrameDrawn = true
            }
            if !showSplash { showDashboard = true }
        }
    }
}

/// Diagnostics go to the console in debug builds only; a release build prints nothing.
/// Declared in the app module, so it is used wherever the code calls `print`.
nonisolated func print(_ items: Any..., separator: String = " ", terminator: String = "\n") {
    #if DEBUG
    Swift.print(items.map { "\($0)" }.joined(separator: separator), terminator: terminator)
    #endif
}
