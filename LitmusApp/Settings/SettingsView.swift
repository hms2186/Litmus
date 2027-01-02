//
//  SettingsView.swift
//  Settings, About You and Privacy & Data, following the Figma frames. The gear button on the home
//  screens opens Settings; the toggles are saved on the device and used where they apply:
//  Widget Timer (the Live Activity during a lap), Study Reminders (a daily notification) and Sound
//  Effects (the engineer's voice). App Blocking is saved as a preference only.
//

import SwiftUI
import UserNotifications

private let settingsRed = Color(red: 255/255, green: 24/255, blue: 48/255)

/// Permission and the Notifications switches in Settings (the notifications themselves are in NotificationManager).
enum StudyReminder {
    /// When the first session starts (Begin or Skip timer): the system prompt appears here, in context. A learner who has
    /// already answered is not asked again.
    static func askOnFirstSession() async {
        if await NotificationManager.shared.authorizedOrAsk() { await NotificationManager.shared.syncProgressReminders() }
    }

    /// A switch was changed. Returns false when it was turned on but the system does not allow notifications, so the switch
    /// can go back off and the learner can be told how to allow them.
    static func changed(_ kind: NotificationPrefs.Kind, on: Bool) async -> Bool {
        if on {
            guard await NotificationManager.shared.authorizedOrAsk() else { return false }
            await PushRegistration.registerIfAuthorized()
        }
        if kind == .focusTimer && !on { NotificationManager.shared.cancelTimerFinished() }
        await NotificationManager.shared.syncProgressReminders()
        if !NotificationPrefs.Kind.allCases.contains(where: NotificationPrefs.isOn) {
            // Off means off: nothing scheduled may still arrive, and no push either
            NotificationManager.shared.cancelAll()
            UIApplication.shared.unregisterForRemoteNotifications()
        }
        return true
    }
}

// MARK: - Shared look of the settings screens

/// Every settings screen is groups of rows, each group one native Liquid Glass card (`litmusGlass`) on the app background. Inside
/// the card the rows are a real (non-scrolling) `List`, so the rows, their layout and the separators between them are the system's,
/// exactly as in the Settings app; the card's height follows the list's content.
enum SettingsStyle {}

extension View {
    /// Kept so every row reads the same; the list gives a row its own padding and height
    func settingsRow() -> some View { self }
}

/// The button style of a row that is itself a button: the whole row is the target and it dims while pressed
struct SettingsRowButton: ButtonStyle {
    var selected = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.55 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

/// The title above a group, drawn by the system as a real `Section("…")` header (the standard header style, as in a `Form`): a
/// list that holds only that section, so its text style, size and position are the official ones.
private struct SettingsSectionHeader: View {
    let title: String
    var body: some View {
        List {
            Section {
                Color.clear.frame(height: 0)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } header: {
                Text(title)
            }
        }
        .listStyle(.insetGrouped)
        .scrollDisabled(true)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 0)
        .listSectionSpacing(0)
        .contentMargins(.vertical, 0, for: .scrollContent)
        .contentMargins(.horizontal, 0, for: .scrollContent)
        .frame(height: 34)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A group of rows in one glass card: a prominent header above it, a footer below it. The rows are a native plain `List` with
/// system separators (starting `inset` points in; 58 clears a row's tile).
struct SettingsGroup<Content: View>: View {
    var header: String?
    var footer: String?
    var inset: CGFloat = 16
    @ViewBuilder var content: Content
    @State private var listHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let header { SettingsSectionHeader(title: header) }
            List {
                // One section, with the separators above its first row and below its last hidden, so only the lines between rows show
                Section {
                    content
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 13, leading: 16, bottom: 13, trailing: 16))
                        .alignmentGuide(.listRowSeparatorLeading) { _ in inset - 16 }
                }
                .listSectionSeparator(.hidden)
            }
            .listStyle(.plain)
            .scrollDisabled(true)
            .scrollContentBackground(.hidden)
            .listRowSeparatorTint(Color.white.opacity(0.16))
            .environment(\.defaultMinListRowHeight, 58)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height } action: { _, height in listHeight = height }
            .frame(height: max(listHeight, 44))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .litmusGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A settings screen's scrolling body: groups stacked 22 pt apart, held to a readable width on a wide screen, with the soft edge
/// under the bar. The large title and background come from `settingsScreen`.
struct SettingsScroll<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(spacing: 22) { content }
                .frame(maxWidth: 680)
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .litmusSoftTopEdge()
    }
}

/// True inside the split view, where one app background sits behind both columns so it runs unbroken between them
private struct SettingsSplitKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var settingsSplit: Bool {
        get { self[SettingsSplitKey.self] }
        set { self[SettingsSplitKey.self] = newValue }
    }
}

/// The size of the whole split view, so each column can draw its part of one app background
private struct SettingsSplitSizeKey: EnvironmentKey { static let defaultValue = CGSize.zero }
extension EnvironmentValues {
    var settingsSplitSize: CGSize {
        get { self[SettingsSplitSizeKey.self] }
        set { self[SettingsSplitSizeKey.self] = newValue }
    }
}

/// Which side of the split view a column is on
private struct SettingsSplitSideKey: EnvironmentKey { static let defaultValue = HorizontalAlignment.trailing }
extension EnvironmentValues {
    var settingsSplitSide: HorizontalAlignment {
        get { self[SettingsSplitSideKey.self] }
        set { self[SettingsSplitSideKey.self] = newValue }
    }
}

/// One column's share of a single app background laid across the whole split view: the full-size background is drawn from the
/// column's outer edge, so that it lines up with the other column with no seam between them. Held to that edge and not placed by
/// where the column is on the screen: as Settings closes, that changes at once, and the picture left the column black.
private struct SpanningBackground: View {
    @Environment(\.settingsSplitSize) private var full
    @Environment(\.settingsSplitSide) private var side
    var body: some View {
        GeometryReader { geo in
            AppBackground()
                .frame(width: full.width, height: full.height)
                .frame(width: geo.size.width, height: geo.size.height, alignment: Alignment(horizontal: side, vertical: .top))
        }
        .ignoresSafeArea()
    }
}

private struct SettingsScreenBackground: ViewModifier {
    @Environment(\.settingsSplit) private var inSplit
    func body(content: Content) -> some View {
        if inSplit { content.background { SpanningBackground() } } else { content.background { AppBackground().ignoresSafeArea() } }
    }
}

extension View {
    /// A settings screen's native large title (it collapses into the bar as the screen scrolls) over the app background
    func settingsScreen(_ title: String) -> some View {
        largeTitle(title).modifier(SettingsScreenBackground())
    }
}

/// The coloured rounded tile with a white symbol, as in the system's Settings: a system colour, regular weight to match the row's
/// text, one colour (monochrome). Decorative, so hidden from VoiceOver (the row carries the label).
struct SettingsTile: View {
    let symbol: String
    let color: Color
    var body: some View {
        Image(systemName: symbol)
            .symbolRenderingMode(.monochrome)
            .font(.system(size: 16, weight: .regular))
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A row's leading tile and title
struct SettingsLabel: View {
    let title: String
    let symbol: String
    let color: Color
    var body: some View {
        HStack(spacing: 12) {
            SettingsTile(symbol: symbol, color: color)
            Text(title)
        }
    }
}

// MARK: - Settings

/// Settings. On a phone it is one list under a large "Settings" title that collapses as it scrolls, each screen pushed with the
/// bar's back button. On an iPad it is a split view: the list is the sidebar (titled "Settings") and the chosen screen is the
/// detail, each with its own navigation title.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var blocker = ScreenTimeManager.shared
    @ObservedObject private var profileStore = ProfileStore.shared
    @State private var showResetApp = false
    @AppStorage("settings_widget_timer") private var widgetTimer = true
    // Read here only for the value shown on the Notifications row; the switches are on its own screen
    @AppStorage(NotificationPrefs.Kind.focusTimer.rawValue) private var focusAlerts = true
    @AppStorage(NotificationPrefs.Kind.dailyReminder.rawValue) private var dailyReminder = true
    @AppStorage(EngineerVoice.soundSettingKey) private var soundEffects = true
    @AppStorage("learner_name") private var learnerName = ""
    @AppStorage("learner_avatar") private var learnerAvatar = 0
    @AppStorage("learner_grade") private var learnerGrade = "Grade 10"
    @AppStorage("learner_curriculum") private var learnerCurriculum = "NCERT"

    @ObservedObject private var backup = CloudBackup.shared
    private enum Screen: Hashable { case about, notifications, accessibility, appBlocking, privacy, iCloud }
    @State private var selection: Screen = .about

    /// Pushed on a navigation stack that already exists (from the gear): the stack's own back button returns. Presented
    /// on its own (from Revise): it brings a stack, with a Close button.
    var embedded = false
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        if embedded {
            content
        } else {
            NavigationStack {
                content
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button(role: .cancel) { dismiss() } label: { Image(systemName: "xmark") }
                                .accessibilityLabel("Close")
                        }
                    }
            }
        }
    }

    private var content: some View {
        Group {
            // The size class decides, not orientation: an iPad is regular both upright and sideways
            if sizeClass == .regular { splitLayout } else { stackLayout }
        }
        .preferredColorScheme(.dark)
        // An alert: it says what will be lost, the destructive choice is named for what it does, and Cancel sits beside it
        .alert("Reset Litmus?", isPresented: $showResetApp) {
            Button("Cancel", role: .cancel) {}
            Button("Reset App", role: .destructive) {
                UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
                profileStore.resetAll()
                dismiss()
            }
        } message: {
            Text("All profiles, coins, streaks and study history on this \(DeviceKind.name) will be deleted, and Litmus will start setup again. This can’t be undone.")
        }
    }

    // MARK: Layouts

    private func title(for screen: Screen) -> String {
        switch screen {
        case .about: return "About You"
        case .notifications: return "Notifications"
        case .accessibility: return "Accessibility"
        case .appBlocking: return "App Blocking"
        case .privacy: return "Privacy & Data"
        case .iCloud: return "iCloud Backup"
        }
    }

    @ViewBuilder private func destination(_ screen: Screen) -> some View {
        switch screen {
        case .about: AboutYouView()
        case .notifications: NotificationsSettingsView()
        case .accessibility: AccessibilitySettingsView()
        case .appBlocking: AppBlockingView()
        case .privacy: PrivacyView()
        case .iCloud: ICloudBackupView()
        }
    }

    private var stackLayout: some View {
        SettingsScroll { groups(split: false) }
            .settingsScreen("Settings")
    }

    /// A split view with its sidebar always showing: the list is titled "Settings", the screen beside it carries its own title.
    private var splitLayout: some View {
        GeometryReader { geo in
            splitColumns
                .environment(\.settingsSplit, true)
                .environment(\.settingsSplitSize, CGSize(width: geo.size.width + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing,
                                                          height: geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom))
        }
        .ignoresSafeArea()
    }

    private var splitColumns: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            SettingsScroll { groups(split: true) }
                // A blur over the background, as in the system's Settings, so the sidebar reads as its own pane
                .background { Rectangle().fill(.ultraThinMaterial).opacity(0.45).ignoresSafeArea() }
                .settingsScreen("Settings")
                .toolbar(removing: .sidebarToggle)
                .toolbar {
                    // The split view brings its own bars, so the pushing stack's bar is hidden and its place is taken here by the
                    // standard back button (or Close, when Settings was presented on its own)
                    ToolbarItem(placement: .topBarLeading) {
                        // A plain bar item: the system draws its round glass and its pointer highlight (HIG, Toolbars). Add no hover
                        // effect or content shape here. They draw a second highlight around the narrow arrow, an oval inside the circle
                        Button(embedded ? "Back" : "Close", systemImage: embedded ? "chevron.backward" : "xmark") { dismiss() }
                    }
                }
                .environment(\.settingsSplitSide, .leading)
                .navigationSplitViewColumnWidth(min: 320, ideal: 360, max: 420)
        } detail: {
            NavigationStack { destination(selection).id(selection) }
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar(.hidden, for: .navigationBar)
    }

    /// The Language row. Off while the app is in English only.
    private static let showsLanguage = false

    // MARK: The groups

    @ViewBuilder private func groups(split: Bool) -> some View {
        SettingsGroup {
            navRow(.about, split: split) { profileRow }
        }
        SettingsGroup(inset: 58) {
            navRow(.notifications, split: split) {
                HStack {
                    SettingsLabel(title: "Notifications", symbol: "bell.badge.fill", color: .red)
                    Spacer(minLength: 8)
                    Text(focusAlerts || dailyReminder ? "On" : "Off").foregroundStyle(.secondary)
                }
            }
        }
        SettingsGroup(inset: 58) {
            toggleRow("Sound Effects", "speaker.wave.3.fill", .pink, $soundEffects)
            toggleRow("Widget Timer", "timer", .orange, $widgetTimer)
            navRow(.appBlocking, split: split) {
                HStack {
                    SettingsLabel(title: "App Blocking", symbol: "hourglass", color: .indigo)
                    Spacer(minLength: 8)
                    // "On" only when apps really would be blocked: the switch alone, without access and chosen apps, blocks nothing
                    Text(!blocker.isAppBlockingEnabled ? "Off" : (blocker.isAuthorized && blocker.hasSelection ? "On" : "Not Set Up"))
                        .foregroundStyle(.secondary)
                }
            }
            navRow(.iCloud, split: split) {
                HStack {
                    SettingsLabel(title: "iCloud Backup", symbol: "icloud.fill", color: .blue)
                    Spacer(minLength: 8)
                    Text(backup.availability == .available ? "On" : "Off").foregroundStyle(.secondary)
                }
            }
        }
        SettingsGroup(inset: 58) {
            navRow(.accessibility, split: split) { SettingsLabel(title: "Accessibility", symbol: "accessibility", color: .blue) }
            // Privacy Policy is inside Privacy & Data
            navRow(.privacy, split: split) { SettingsLabel(title: "Privacy & Data", symbol: "hand.raised.fill", color: .blue) }
            Link(destination: AppLinks.supportMailto) {
                SettingsLabel(title: "Support", symbol: "envelope.fill", color: .blue)
            }
            .buttonStyle(SettingsRowButton())
            // Hidden while English is the only language; turn showsLanguage on when another is added
            if Self.showsLanguage {
                LabeledContent {
                    Text("English")
                } label: {
                    SettingsLabel(title: "Language", symbol: "globe", color: .gray)
                }
                .settingsRow()
            }
        }
        SettingsGroup(footer: "Independent study aid. Not affiliated with or endorsed by NCERT.", inset: 58) {
            Button { NotificationCenter.default.post(name: .litmusReplayTour, object: nil) } label: {
                SettingsLabel(title: "Take the Tour", symbol: "sparkles", color: .indigo)
            }
            .buttonStyle(SettingsRowButton())
        }
        // Last and apart from the rest: erases everything on this iPad and returns to first-time setup
        SettingsGroup(inset: 58) {
            Button(role: .destructive) { showResetApp = true } label: {
                SettingsLabel(title: "Reset App", symbol: "arrow.counterclockwise", color: .red)
                    .foregroundStyle(.red)
            }
            .buttonStyle(SettingsRowButton())
            // The tour is a demo that saves nothing, so nothing can be erased from inside it
            .disabled(CoachDemo.isRunning)
            .opacity(CoachDemo.isRunning ? 0.4 : 1)
        }
    }

    /// A row that opens a screen: a native link (with the system's chevron) on its own, or selecting the screen beside the list in
    /// the split view
    @ViewBuilder
    private func navRow<Label: View>(_ screen: Screen, split: Bool, @ViewBuilder label: () -> Label) -> some View {
        if split {
            Button { selection = screen } label: { label() }
                .buttonStyle(SettingsRowButton())
                .listRowBackground(selection == screen ? Color.white.opacity(0.18) : Color.clear)
                .accessibilityAddTraits(selection == screen ? .isSelected : [])
        } else {
            NavigationLink { destination(screen) } label: { label() }
        }
    }

    /// The learner at the top: picture, name, and what they study
    private var profileRow: some View {
        HStack(spacing: 14) {
            ProfileAvatar(index: learnerAvatar, size: 56, ring: .clear, name: learnerName)
            VStack(alignment: .leading, spacing: 2) {
                Text(learnerName.isEmpty ? "Driver" : learnerName).font(.title3.weight(.semibold)).lineLimit(1)
                Text("\(learnerCurriculum) · \(learnerGrade)").font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("About You, \(learnerName.isEmpty ? "Driver" : learnerName), \(learnerCurriculum), \(learnerGrade)")
    }

    private func toggleRow(_ title: String, _ symbol: String, _ color: Color, _ binding: Binding<Bool>) -> some View {
        Toggle(isOn: binding) { SettingsLabel(title: title, symbol: symbol, color: color) }
            .tint(.green)
            .settingsRow()
    }
}

// MARK: - Notifications

/// Settings > Notifications: two switches. Study Reminders covers the daily reminder, streak protection and concept review
/// nudges together, so a learner decides about one thing, not four.
struct NotificationsSettingsView: View {
    @AppStorage(NotificationPrefs.Kind.focusTimer.rawValue) private var focusAlerts = true
    @AppStorage(NotificationPrefs.Kind.dailyReminder.rawValue) private var studyReminders = true
    @State private var interval = NotificationPrefs.interval
    @State private var reminderTime = NotificationPrefs.dailyTime
    @State private var blocked = false
    @State private var showDenied = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        SettingsScroll {
            SettingsGroup(footer: "Tells you when a focus session has finished.") {
                toggleRow("Focus Timer Alerts", "timer.circle.fill", .red, $focusAlerts)
            }
            SettingsGroup(footer: blocked
                          ? "Notifications are off for Litmus. Turn a switch on to open Settings and allow them."
                          : reminderFooter,
                          inset: 58) {
                toggleRow("Study Reminders", "bell.fill", .orange, $studyReminders)
                if studyReminders {
                    Picker(selection: $interval) {
                        ForEach(ReminderInterval.allCases) { Text($0.title).tag($0) }
                    } label: {
                        SettingsLabel(title: "Remind Me", symbol: "repeat", color: .blue)
                    }
                    .pickerStyle(.menu)
                    .tint(.secondary)
                    .settingsRow()
                    if interval == .daily {
                        DatePicker(selection: $reminderTime, displayedComponents: .hourAndMinute) {
                            SettingsLabel(title: "Time", symbol: "clock.fill", color: .teal)
                        }
                        .settingsRow()
                    }
                }
            }
        }
        .settingsScreen("Notifications")
        .onChange(of: focusAlerts) { _, on in
            Task {
                let ok = await StudyReminder.changed(.focusTimer, on: on)
                if on && !ok { focusAlerts = false; showDenied = true }
                await refresh()
            }
        }
        .onChange(of: studyReminders) { _, on in
            Task {
                let ok = await StudyReminder.changed(.dailyReminder, on: on)
                if on && !ok { studyReminders = false; showDenied = true; await refresh(); return }
                // The three study notifications follow the one switch
                for kind in [NotificationPrefs.Kind.streakProtection, .conceptReview] {
                    UserDefaults.standard.set(on, forKey: kind.rawValue)
                }
                _ = await StudyReminder.changed(.streakProtection, on: on)
                await refresh()
            }
        }
        .onChange(of: interval) { _, new in
            NotificationPrefs.interval = new
            reschedule()
        }
        .onChange(of: reminderTime) { _, time in
            NotificationPrefs.dailyTime = time
            reschedule()
        }
        .task { await refresh() }
        // Actionable, so an alert fits: it offers the one thing that fixes it
        .alert("Notifications Are Off", isPresented: $showDenied) {
            Button("Cancel", role: .cancel) {}
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .keyboardShortcut(.defaultAction)
        } message: {
            Text("Allow notifications for Litmus in Settings to get these alerts.")
        }
    }

    private var reminderFooter: String {
        let extras = "Also covers your streak and concepts worth a second look. Litmus never sends offers or shows your marks."
        guard studyReminders else { return "Reminders to study, to keep your streak and to look again at a concept. Litmus never sends offers or shows your marks." }
        if interval == .daily { return "One reminder a day. " + extras }
        return "Reminders come through the day, never at night, and stop once you reach your daily goal. " + extras
    }

    private func reschedule() {
        Task {
            // The switch starts on, so choosing when is the first time many are asked for permission
            await NotificationManager.shared.authorizedOrAsk()
            await NotificationManager.shared.syncProgressReminders()
            await refresh()
        }
    }

    private func refresh() async {
        blocked = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    private func toggleRow(_ title: String, _ symbol: String, _ color: Color, _ binding: Binding<Bool>) -> some View {
        Toggle(isOn: binding) { SettingsLabel(title: title, symbol: symbol, color: color) }
            .tint(.green)
            .settingsRow()
    }
}

// MARK: - About You

/// About You as grouped lists under a large title, the same upright and sideways: the learner at the top, then Profile, Study,
/// Recent Sessions, and the one destructive action last and apart.
struct AboutYouView: View {
    @ObservedObject private var progress = StudyProgressManager.shared
    @ObservedObject private var profileStore = ProfileStore.shared
    @State private var confirmDeleteProfile = false
    @AppStorage("learner_name") private var name = ""
    @AppStorage("learner_curriculum") private var curriculum = "NCERT"
    @AppStorage("learner_grade") private var grade = "Grade 10"
    @AppStorage("learner_daily_goal_minutes") private var dailyGoal = 120
    @AppStorage("learner_avatar") private var avatar = 0

    @State private var showAllSessions = false
    @State private var editingName = false
    @State private var nameDraft = ""
    @State private var editingAvatar = false
    @State private var editingGoal = false
    @State private var showCalendar = false
    /// The daily goal when its sheet opened, so Cancel can put it back
    @State private var goalAtOpen: Int?


    var body: some View {
        SettingsScroll {
            header
            SettingsGroup(header: "Profile", footer: "Deleting a profile removes this learner’s coins, streaks and study history.") { profileRows }
            SettingsGroup(header: "Study") { studyRows }
            if !progress.sessions.isEmpty {
                SettingsGroup(header: "Recent Sessions") { recentRows }
            }
        }
        .settingsScreen("About You")
        .alert("Your Name", isPresented: $editingName) {
            TextField("Name", text: $nameDraft)
            Button("Cancel", role: .cancel) {}
            Button("Save") { name = String(nameDraft.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30)) }
        }
        .alert("Delete “\(name.isEmpty ? "this profile" : name)”?", isPresented: $confirmDeleteProfile) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { profileStore.deleteActive() }
        } message: {
            Text(profileStore.isOnlyProfile
                 ? "This is the only profile. Deleting it removes its coins, streaks and study history and starts setup again. This can’t be undone."
                 : "Its coins, streaks and study history will be removed. This can’t be undone.")
        }
        .sheet(isPresented: $editingAvatar) { AvatarPicker(selection: $avatar) }
        .sheet(isPresented: $editingGoal) { goalEditor }
        .sheet(isPresented: $showAllSessions) { allSessionsSheet }
        .sheet(isPresented: $showCalendar) { StudyCalendarSheet().presentationSizing(.page) }
    }

    // MARK: Header

    /// Centred, like the system's account page: the picture (itself the control, with "edit" along its lower edge), the name, and
    /// what they study
    private var header: some View {
        VStack(spacing: 6) {
            Button { editingAvatar = true } label: { EditablePicture(index: avatar, name: name, size: 104) }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit profile picture")
            Text(name.isEmpty ? "Driver" : name)
                .font(.title2.weight(.bold))
                .lineLimit(1)
                .padding(.top, 6)
            Text("\(curriculum) · \(ordinal(grade))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    // MARK: Profile

    @ViewBuilder private var profileRows: some View {
        Button { nameDraft = name; editingName = true } label: {
            LabeledContent("Name") { Text(name.isEmpty ? "Driver" : name) }
        }
        .buttonStyle(SettingsRowButton())
        // NCERT is the only curriculum, so this is a plain value. A profile saved with another one is put back to it
        LabeledContent("Curriculum") { Text("NCERT") }
            .settingsRow()
            .onAppear { curriculum = "NCERT" }
        // The class is chosen with the system pop-up picker: tap it, pick from the list
        LabeledContent("Grade") {
            // The same classes as in setup: every one the app has lessons for
            Picker("Grade", selection: $grade) { ForEach(6...10, id: \.self) { Text("\($0)th").tag("Grade \($0)") } }
                .labelsHidden()
                .pickerStyle(.menu)
        }
        .settingsRow()
        // The one destructive action, last in the card: red, and it asks before anything is removed
        Button(role: .destructive) { confirmDeleteProfile = true } label: {
            Text("Delete Profile").foregroundStyle(.red)
        }
        .buttonStyle(SettingsRowButton())
        .disabled(CoachDemo.isRunning)
        .opacity(CoachDemo.isRunning ? 0.4 : 1)
    }

    // MARK: Study

    @ViewBuilder private var studyRows: some View {
        let minutes = Int(progress.studiedMinutesToday.rounded())
        let fraction = min(1, progress.studiedMinutesToday / Double(max(dailyGoal, 1)))
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Today")
                Spacer()
                Button("Edit Goal") { editingGoal = true }
                    .litmusGlassButton()
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
            }
            Text(minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m")
                .font(.largeTitle.weight(.bold))
                .contentTransition(.numericText())
            // The system's own progress view, goal as its total. Drawn at its standard 4 pt it reads as a hairline, so the bar alone
            // is scaled to a thicker track and its labels sit outside it
            HStack {
                Text("Daily Goal").foregroundStyle(.secondary)
                Spacer()
                Text("\(Int((fraction * 100).rounded()))% of \(goalLabel(dailyGoal))").foregroundStyle(.secondary)
            }
            .font(.subheadline)
            GoalBar(fraction: fraction, height: 12)
                .padding(.vertical, 2)
                .accessibilityElement()
                .accessibilityLabel("Daily goal")
                .accessibilityValue("\(Int((fraction * 100).rounded())) percent of \(goalLabel(dailyGoal))")
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)

        if let last = progress.sessions.first {
            VStack(alignment: .leading, spacing: 10) {
                Text("Last Session")
                HStack(spacing: 14) {
                    sessionThumb(last, size: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(last.topic).font(.headline).lineLimit(2)
                        Text("\(last.subject.isEmpty ? "Science" : last.subject) · \(when(last.date)) · \(max(1, last.seconds / 60)) min")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                if let note = last.reviewNote {
                    Label("Needs review: \(note)", systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.yellow)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Label("Nothing to review", systemImage: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        } else {
            LabeledContent("Last Session") { Text("None yet") }.settingsRow()
        }

        // The whole row opens the month calendar (a year of history); the chevron is the standard disclosure indicator
        Button { showCalendar = true } label: {
            HStack {
                SettingsLabel(title: "Calendar", symbol: "calendar", color: .red)
                Spacer(minLength: 8)
                Text(Date().formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))).foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(SettingsRowButton())
        .accessibilityHint("Opens the month calendar")
    }

    @ViewBuilder private var recentRows: some View {
        ForEach(progress.sessions.prefix(3)) { record in sessionRow(record) }
        if progress.sessions.count > 3 {
            // The rest opens in a sheet, so this screen stays short
            Button("Show All") { showAllSessions = true }
                .buttonStyle(SettingsRowButton())
                .foregroundStyle(AppTheme.accent)
                .accessibilityHint("Opens every recent session")
        }
    }

    private func sessionRow(_ record: StudySession) -> some View {
        HStack(spacing: 12) {
            sessionThumb(record, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(record.topic).lineLimit(2)
                Text(when(record.date)).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text("\(max(1, record.seconds / 60)) min").foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    /// Every recent session in a sheet: a plain list under a title, closed with Close
    private var allSessionsSheet: some View {
        NavigationStack {
            List(progress.sessions.prefix(30)) { record in sessionRow(record).listRowBackground(Color.white.opacity(0.08)) }
                .scrollContentBackground(.hidden)
                .navigationTitle("Recent Sessions")
                .navigationBarTitleDisplayMode(.inline)
                // Only a list to read, so it closes with Close on the leading edge (HIG: Sheets)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .cancel) { showAllSessions = false } label: { Image(systemName: "xmark") }
                            .tint(.white)
                            .accessibilityLabel("Close")
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(.regularMaterial)
        .preferredColorScheme(.dark)
    }

    private func sessionThumb(_ record: StudySession, size: CGFloat) -> some View {
        let image = AboutYouView.diagram(for: record.topic)
        return ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.08, green: 0.10, blue: 0.35), Color(red: 0.35, green: 0.05, blue: 0.15)], startPoint: .topLeading, endPoint: .bottomTrailing))
            if let image {
                Image(image).resizable().scaledToFit().padding(4).background(ConceptDiagrams.backdrop(for: image).opacity(0.9), in: RoundedRectangle(cornerRadius: 8, style: .continuous)).padding(3)
            } else {
                Image(systemName: "atom").font(.system(size: size * 0.45)).foregroundStyle(.white.opacity(0.85))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private static func diagram(for topic: String) -> String? {
        guard let match = CurriculumCatalog.shared.topic(withTitle: topic) else { return nil }
        return FlashcardLibrary.cards(for: match).first(where: { $0.imageName != nil })?.imageName
    }

    private func when(_ date: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        if Calendar.current.isDateInToday(date) { return "Today, \(time)" }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday, \(time)" }
        return date.formatted(.dateTime.day().month(.abbreviated)) + ", " + time
    }

    // MARK: Daily goal

    private func goalLabel(_ minutes: Int) -> String { DailyGoalChoices.label(minutes) }

    /// The same wheel as setup asks the daily goal with: 5 to 120 minutes, in steps of 5
    private var goalEditor: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("How much time do you want to study every day?")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Text("A day counts toward your streak once you reach it.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    // Whole, on as many lines as it needs: the closed Duo cut it off with "…"
                    .fixedSize(horizontal: false, vertical: true)
                Picker("Daily Study Time", selection: $dailyGoal) {
                    ForEach(DailyGoalChoices.choices(including: goalAtOpen ?? dailyGoal), id: \.self) { minutes in
                        Text(DailyGoalChoices.label(minutes)).tag(minutes)
                    }
                }
                .pickerStyle(.wheel)
                .frame(height: 180)
                .clipped()
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .navigationTitle("Daily Goal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Cancel on the left puts the goal back as it was when the sheet opened; Done on the right keeps the one chosen
                // (the wheel changes it as it turns, so Cancel has something to undo)
                ToolbarItem(placement: .cancellationAction) {
                    SheetCancelButton {
                        if let goalAtOpen { dailyGoal = goalAtOpen }
                        editingGoal = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) { SheetDoneButton { editingGoal = false } }
            }
            .onAppear { goalAtOpen = dailyGoal }
        }
        // At large text sizes the content needs more room, so the sheet can be pulled up, and the grabber shows it can
        .presentationDetents([.height(400), .large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }

    private func ordinal(_ grade: String) -> String {
        let digits = grade.filter(\.isNumber)
        return digits.isEmpty ? grade : "\(digits)th"
    }
}

// MARK: - iCloud Backup

struct ICloudBackupView: View {
    @ObservedObject private var backup = CloudBackup.shared
    @State private var confirmRestore = false

    private var isOn: Bool { backup.availability == .available }
    private var lastBackup: String {
        guard isOn, let date = backup.lastBackup else { return "Never" }
        return date.formatted(.relative(presentation: .named))
    }

    var body: some View {
        SettingsScroll {
            // What is happening now: one fact to a row, the value on the trailing edge (the standard list layout)
            SettingsGroup(footer: isOn
                          ? "Your progress is backed up automatically. Only a summary is kept, never your spoken answers."
                          : "To back up your progress, sign in to iCloud in the Settings app and turn on iCloud Drive.", inset: 58) {
                LabeledContent {
                    Text(isOn ? "On" : "Off")
                } label: {
                    SettingsLabel(title: "Status", symbol: "icloud.fill", color: .blue)
                }
                .settingsRow()
                LabeledContent {
                    Text(lastBackup)
                } label: {
                    SettingsLabel(title: "Last Backup", symbol: "clock.fill", color: .gray)
                }
                .settingsRow()
            }
            // What can be done: each action reads as an action (an icon, left aligned) and dims when it cannot be used
            SettingsGroup(footer: backup.message
                          ?? "Restoring adds anything missing on this \(DeviceKind.name) and never replaces newer progress.", inset: 58) {
                Button { backup.message = backup.backUpNow() ? "Backed up just now." : "Couldn’t back up right now." } label: {
                    SettingsLabel(title: "Back Up Now", symbol: "icloud.and.arrow.up.fill", color: .blue)
                }
                .buttonStyle(SettingsRowButton())
                .disabled(!isOn)
                .opacity(isOn ? 1 : 0.4)
                Button { confirmRestore = true } label: {
                    SettingsLabel(title: "Restore from iCloud", symbol: "icloud.and.arrow.down.fill", color: .green)
                }
                .buttonStyle(SettingsRowButton())
                .disabled(!isOn || !backup.hasBackup)
                .opacity(isOn && backup.hasBackup ? 1 : 0.4)
                .confirmationDialog("Restore from iCloud?", isPresented: $confirmRestore, titleVisibility: .visible) {
                    Button("Restore") { backup.restore() }
                } message: {
                    Text("Progress from your iCloud backup is added to this \(DeviceKind.name). Newer progress here is kept.")
                }
            }
        }
        .settingsScreen("iCloud Backup")
        // The account may have been signed in or out since launch
        .onAppear { backup.refresh() }
    }
}

// MARK: - Privacy & Data

struct PrivacyView: View {
    @ObservedObject private var progress = StudyProgressManager.shared
    @State private var confirmDelete = false

    var body: some View {
        SettingsScroll {
            SettingsGroup(inset: 58) {
                note("mic", .red, "Your voice and speech", "Speech is turned into text on this \(DeviceKind.name) when your device supports it. If it doesn’t, Apple’s speech service processes the audio. Recordings aren’t kept after your explanation is checked.")
                note("cpu", .indigo, "Answers are checked on the device", "Your explanations are checked on this \(DeviceKind.name). Litmus doesn’t send them to its own or anyone else’s grading server.")
                note("internaldrive", .gray, "What is saved", "Your profile, coins, streaks, study minutes, recent sessions and results are saved on this \(DeviceKind.name). There are no Litmus servers.")
                note("text.quote", .orange, "Saved explanations", "An explanation graded “Likely mastered” may be kept as text on this \(DeviceKind.name), with quotes and notes from checking, so it can be checked again. It’s removed after 30 days, the next time Litmus opens. It goes sooner if a new check confirms it, a newer answer replaces it, you review it, or you use Delete My Study History, Delete Profile or Reset App. Voice recordings aren’t kept.")
                note("icloud", .blue, "Your iCloud backup", "If you’re signed in to iCloud, a progress summary is also kept in your own private iCloud, so it can come back if Litmus is deleted. It holds your name, grade and profile settings, coins, streaks, study days with their topics and minutes, and your result for each concept. It never holds recordings or what you said or wrote, and we can’t see it.")
            }
            SettingsGroup(inset: 58) {
                Link(destination: AppLinks.privacyPolicy) {
                    SettingsLabel(title: "Privacy Policy", symbol: "doc.text.fill", color: .gray)
                }
                .buttonStyle(SettingsRowButton())
            }
            SettingsGroup(footer: "Streaks, study minutes and sessions are cleared, here and in your iCloud backup. Saved explanations are deleted too. Your coins stay.") {
                Button(role: .destructive) { confirmDelete = true } label: {
                    Text("Delete My Study History").foregroundStyle(.red).frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsRowButton())
                // On the button itself, so the dialog opens from it: on the whole screen it pointed at the sidebar
                .confirmationDialog("Delete your study history?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Delete History", role: .destructive) {
                        progress.clearStudyData()
                        LitmusApp.eraseSavedAnswers(for: ProfileStore.shared.activeStorageKey)
                        CloudBackup.shared.clearHistory(of: ProfileStore.shared.activeID)
                    }
                } message: {
                    Text("Streaks, study minutes and sessions will be cleared, here and in your iCloud backup. Saved explanations will be deleted too. Your coins stay.")
                }
            }
        }
        .settingsScreen("Privacy & Data")
    }

    private func note(_ symbol: String, _ color: Color, _ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SettingsLabel(title: title, symbol: symbol, color: color).font(.headline)
            Text(text).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .settingsRow()
        .accessibilityElement(children: .combine)
    }
}

/// A profile picture that is its own edit control: a soft shade with "edit" always along its lower edge (touch has no
/// hover). No highlight plate and no ring.
private struct EditablePicture: View {
    var index: Int
    var name: String
    var size: CGFloat = 128

    var body: some View {
        ProfileAvatar(index: index, size: size, ring: .clear, name: name)
            .overlay(alignment: .bottom) {
                Text("edit")
                    .scaledFont(size: size < 110 ? 13 : 15, weight: .semibold)
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16).padding(.bottom, size < 110 ? 6 : 10)
                    .background(LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom))
            }
            .clipShape(Circle())
            .contentShape(Circle())
    }
}
