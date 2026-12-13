//
//  HomeView.swift
//  Home screen, matching the Figma "Home" frame: greeting and Weekly Streaks on top, the
//  "Ready for the session?" card in the middle, and the Revise card with Study analysis below.
//  Chapters and topics come from the loaded NCERT curriculum, so a chosen topic is exactly what
//  the engine grades.
//

import SwiftUI
import TipKit

struct HomeView: View {
    @Binding var customTopicText: String
    /// The curriculum topic picked here; the Explain screens grade and title exactly this one.
    @Binding var chosenTopic: NCERTTopic?
    @Binding var studentCountry: StudentCountry
    var activeProfile: LearnerUserProfile
    var onStartLap: () -> Void
    /// Opens the deck of a chapter: its name and its subject
    var onNavigateToRevise: ((String, String) -> Void)? = nil
    /// Set by the Timer's "Change" button: Home opens the topic list of the chapter that is chosen now.
    @Binding var openTopicsRequest: Bool
    /// "Continue" on a session whose focus time is done: straight to the explanation
    var onContinueExplain: () -> Void = {}

    @ObservedObject private var catalog = CurriculumCatalog.shared
    @ObservedObject private var progressManager = StudyProgressManager.shared
    @ObservedObject private var tourState = CoachTourState.shared
    @Environment(\.appReduceMotion) private var reduceMotion
    /// The day the calendar sheet opens on, from Study activity
    @State private var calendarDay: CalendarDay?
    private let calendarTip = StudyCalendarTip()
    private let scrollTip = HomeScrollTip()
    private struct CalendarDay: Identifiable { let id: Date }
    @AppStorage("learner_daily_goal_minutes") private var dailyGoal = 120
    @State private var subject: Subject = .science
    /// Class 9 Social Science is two books; which one the tiles show
    @State private var socialPart: SocialPart = .one
    /// Class 10 Social Science is four books; which one the tiles show
    @State private var socialBranch: SocialBranch = .history
    @State private var chapterName = ""
    /// The chapter whose topics are open (pushed on the navigation stack)
    @State private var openChapter: OpenChapter?
    /// The day of this week whose studied topics are showing
    @State private var streakDay: StreakDay?
    private struct StreakDay: Identifiable { let id: Date }
    private struct OpenChapter: Identifiable { let id: String }
    @State private var revisePage = 0
    @State private var reviseChapters: [DeckChapter] = []
    @State private var chapterCovers: [String: String] = [:]
    @State private var isVisible = false
    @State private var topicEntryID = ""
    @State private var chapterQuery = ""
    @Namespace private var chapterZoom
    @State private var chapterSearch = ""
    @State private var topicQuery = ""
    @FocusState private var focusedField: Field?
    private enum Field { case chapter, topic }
    /// The width of the screen: measured from a spacer that the content cannot widen
    @State private var screenWidth: CGFloat = HomeView.startingWidth
    @State private var hasMeasured = false
    /// Width of the scrolling chapter tiles, measured so a whole number of tiles fits
    @State private var shelfWidth: CGFloat = 0
    @State private var firstScreenHeight: CGFloat = 730
    /// The Figma frame is 1312 points wide; everything on the first screen is sized from it and scales with the screen.
    @Environment(\.litmusScale) private var litmusScale
    private var isPortrait: Bool { screenWidth < 1100 }
    /// The window's own width, so the first frame already has the right layout. A fixed landscape guess drew the wide
    /// layout first on a narrow screen (and the other way about) and then moved everything.
    /// The window's design-space width, matching `DesignScaled`, so Frame 1 matches the settled layout on every device.
    private static func designCanvasWidth(for size: CGSize) -> CGFloat {
        guard size.width > 0, size.height > 0 else { return 1194 }
        let reference = size.width >= size.height ? CGSize(width: 1194, height: 834) : CGSize(width: 834, height: 1194)
        let raw = min(size.width / reference.width, size.height / reference.height)
        let scale = abs(raw - 1) <= 0.04 ? 1 : min(max(raw, 0.85), 1.25)
        return size.width / scale
    }
    private static var startingWidth: CGFloat {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let size = (scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first)?.bounds.size
            ?? scene?.screen.bounds.size
            ?? CGSize(width: 1194, height: 834)
        return designCanvasWidth(for: size)
    }
    private var scale: CGFloat { screenWidth / (isPortrait ? 820 : 1312) }
    /// The window's design-space width right now (0 when there is none yet)
    private static var liveDesignWidth: CGFloat {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        guard let size = (scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first)?.bounds.size,
              size.width > 0 else { return 0 }
        return designCanvasWidth(for: size)
    }


    private enum Subject: String, CaseIterable, Identifiable {
        case science = "Science"
        case socialScience = "Social Science"
        var id: String { rawValue }
    }

    // Figma palette
    private let yellow = AppTheme.focusGold
    private let teal = Color(red: 26/255, green: 188/255, blue: 156/255)
    private let dayLabels = ["S", "M", "T", "W", "Th", "F", "Sa"]

    init(
        customTopicText: Binding<String>,
        chosenTopic: Binding<NCERTTopic?> = .constant(nil),
        studentCountry: Binding<StudentCountry> = .constant(.india),
        activeProfile: LearnerUserProfile = sampleLearnerProfiles[0],
        onStartLap: @escaping () -> Void,
        onNavigateToRevise: ((String, String) -> Void)? = nil,
        openTopicsRequest: Binding<Bool> = .constant(false),
        onContinueExplain: @escaping () -> Void = {}
    ) {
        self.onContinueExplain = onContinueExplain
        self._openTopicsRequest = openTopicsRequest
        self._customTopicText = customTopicText
        self._chosenTopic = chosenTopic
        self._studentCountry = studentCountry
        self.activeProfile = activeProfile
        self.onStartLap = onStartLap
        self.onNavigateToRevise = onNavigateToRevise
        let digits = activeProfile.academicYear.filter(\.isNumber)
        let initialGrade = CurriculumCatalog.shared.grades.contains("Class \(digits)") ? "Class \(digits)" : "Class 10"
        if CurriculumCatalog.shared.isLoaded {
            let loaded = Self.loadCoverState(forGrade: initialGrade)
            _reviseChapters = State(initialValue: loaded.reviseChapters)
            _chapterCovers = State(initialValue: loaded.covers)
        }
    }

    // MARK: - Curriculum choices

    /// "Grade 10" in the profile is "Class 10" in the curriculum files; a class with no chapters yet uses Class 10.
    private var grade: String {
        let digits = activeProfile.academicYear.filter(\.isNumber)
        return catalog.grades.contains("Class \(digits)") ? "Class \(digits)" : "Class 10"
    }

    private var chapters: [ChapterData] {
        switch subject {
        case .science:
            return catalog.chapters(forGrade: grade, subject: "Science")
        case .socialScience:
            var seen = Set<String>()
            return catalog.socialBranches
                .flatMap { catalog.chapters(forGrade: grade, subject: "Social Science", branch: $0) }
                .filter { seen.insert($0.chapterName).inserted }
                // In textbook order, so the number on the tile matches the number on its cover
                .enumerated()
                .sorted { (a, b) in
                    let x = DeckChapter.bookOrder(a.element.chapterName), y = DeckChapter.bookOrder(b.element.chapterName)
                    return x == y ? catalog.textbookIndex(a.element) < catalog.textbookIndex(b.element) : x < y
                }
                .map(\.element)
                .filter { !showsPartPicker || FlashcardLibrary.isInPart($0.chapterName, part: socialPart) }
                .filter { !showsBranchPicker || socialBranch.contains(subject: $0.subject) }
        }
    }

    private var showsPartPicker: Bool { subject == .socialScience && grade == "Class 9" }
    private var showsBranchPicker: Bool { subject == .socialScience && grade == "Class 10" }

    private var topics: [NCERTTopic] {
        guard let chapter = chapters.first(where: { $0.chapterName == chapterName }) else { return [] }
        return catalog.topics(forChapter: chapter)
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 4..<12: "Good morning"
        case 12..<17: "Good afternoon"
        default: "Good evening"
        }
    }

    private func d(_ figma: CGFloat) -> CGFloat { figma * scale }

    /// Unified continuous squircle radius shared across all five Home cards (`Daily goal`,
    /// `Choose a Chapter` shelf, `Continue where you left off`, `Weekly Streaks`, and `Study activity`).
    private var homeCardCornerRadius: CGFloat {
        isPhoneWidth ? d(40) : d(26)
    }

    /// Adaptive square tile size for the Choose a Chapter dock across portrait/landscape iPhone, iPad, and Split View.
    private var chapterTileBase: CGFloat { d(isPortrait ? 250 : 290) }
    /// Sideways on a phone the gap between tiles is the one they have upright (about 10 pt), not the wider iPad gap
    private var chapterTileSpacing: CGFloat { isPhoneLandscape ? d(10.5) : (isPhoneWidth ? d(20) : d(14)) }

    /// How many tiles are in view across the shelf, counting the cut-off one. The next tile is deliberately left peeking
    /// (Apple's guidance for horizontal scrollers: show that there is more beyond the edge). A phone shows about 2.3 tiles
    /// upright and as many sideways as keep the tile near its upright size; an iPad shows the count nearest the designed tile size, less half a tile.
    private var chapterVisibleTiles: CGFloat {
        guard shelfWidth > 0 else { return 0 }
        if isPhoneWidth { return 2.3 }
        if isPhoneLandscape {
            // Sideways the shelf is wide but short: keep the tiles about the size they have upright (about 145 pt) and show
            // more of them, with the next one still peeking, instead of stretching three across the wide shelf
            return max(2.5, ((shelfWidth + chapterTileSpacing) / (145 + chapterTileSpacing)).rounded() - 0.5)
        }
        // On a larger iPad the whole drawing is magnified, which would keep the same few tiles on every size. HIG: judge by the
        // space available. So tiles are counted from the real screen width: a target tile size in screen points, per orientation.
        let s = max(litmusScale, 0.01)
        let realTile: CGFloat = isPortrait ? 175 : 230
        let count = max(2, ((shelfWidth * s + chapterTileSpacing * s) / (realTile + chapterTileSpacing * s)).rounded())
        return count - 0.5
    }

    /// Square tile side, measured from the shelf itself so the peek holds in every orientation and window size; before the
    /// first measurement it is the designed size.
    private var chapterTileSide: CGFloat {
        let visible = chapterVisibleTiles
        guard visible > 0 else { return chapterTileBase }
        return max(1, (shelfWidth - chapterTileSpacing * visible.rounded(.down)) / visible)
    }

    /// How much larger or smaller than designed the tile is; the card's labels and padding follow it.
    private var chapterTileFactor: CGFloat { chapterTileSide / chapterTileBase }

    /// Inner Apple TV–style continuous squircle radius derived from rendered tile size (`min(width, height) * 0.125`).
    private var chapterCardCornerRadius: CGFloat {
        chapterTileSide * 0.125
    }

    // MARK: - Layout

    /// Greeting and subject on the left, Weekly Streaks (with the engineer waving) on the right; then the chapters to pick
    /// from, the topics of the chosen one with Start, and last Revise beside Study analysis. In portrait the top row stacks.
    private var firstScreen: some View {
        VStack(alignment: .leading, spacing: isPhoneWidth ? 32 : d(28)) {
            // An iPhone turned sideways is as wide as the landscape iPad drawing, so it gets the same row: the greeting with Daily goal beside it
            // One set of views for both arrangements, so turning the device moves them instead of rebuilding them
            let stacked = isPortrait && !isPhoneLandscape
            let topRow = stacked
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: isPhoneWidth ? 20 : d(20)))
                : AnyLayout(HStackLayout(alignment: isPhoneLandscape ? .center : .top, spacing: d(36)))
            topRow {
                greetingHeader
                if !stacked { Spacer(minLength: 0) }
                dailyGoalCard
                    .frame(width: stacked ? nil : d(480), height: stacked || isPhoneLandscape ? nil : d(140))
                    .frame(minHeight: stacked || isPhoneLandscape ? d(140) : nil)
                    .coachTarget(.dailyGoal, cornerRadius: homeCardCornerRadius)
            }

            // Extra space sets today's summary apart from the choosing below it
            chapterSection
                .padding(.top, d(24))

            // At the foot of the first screen, pointing down at what is still out of sight
            if !tourState.isShowing {
                TipView(scrollTip, arrowEdge: .bottom)
                    .transition(.opacity)
            }

            // Only while a session is waiting to be finished
            if progressManager.incompleteSession != nil {
                // Room above the box for the engineer, who leans on its top edge and points down at it
                continueSection
                    .overlayPreferenceValue(StartButtonBoundsKey.self) { anchor in
                        GeometryReader { proxy in
                            if let anchor {
                                let buttonMidX = proxy[anchor].midX
                                let engineerWidth = d(170) * 1.02
                                engineerPointing
                                    .offset(x: buttonMidX - engineerWidth / 2)
                            }
                        }
                    }
                    .padding(.top, d(isPortrait ? 110 : 120))
            }

            // The week's streaks, with the look back below them
            weeklyStreaksCard
                // Set here, not on the tip: a tip that is not eligible yet is not drawn, so its own task would never run
                .task(id: progressManager.hasFinishedSession) { StudyCalendarTip.hasStudied = progressManager.hasFinishedSession }

            // Inline, so it covers nothing: it sits just above Study activity and points down at it
            if !tourState.isShowing {
                TipView(calendarTip, arrowEdge: .bottom)
                    .transition(.opacity)
            }

            // Revise arrives once a session has been finished; until then Study activity has the whole row
            Group {
            if revisePages.isEmpty {
                studyAnalysisCard
                    .frame(height: isPhoneWidth ? 420 : reviseSide)
            } else if isPhoneWidth {
                // A phone has no room for the two side by side: Revise as a full-width square, Study analysis under it
                VStack(spacing: 24) {
                    reviseCard
                        .frame(maxWidth: .infinity)
                        .aspectRatio(1, contentMode: .fit)
                    studyAnalysisCard
                        .frame(height: 420)
                }
            } else {
                HStack(alignment: .top, spacing: d(24)) {
                    reviseCard
                        .frame(width: reviseSide, height: reviseSide)
                    studyAnalysisCard
                        .frame(maxHeight: reviseSide)
                }
            }
            }
            // Most of this last row on screen means the learner has found what is below
            .onScrollVisibilityChange(threshold: 0.6) { visible in
                if visible && !CoachDemo.isRunning { scrollTip.invalidate(reason: .actionPerformed) }
            }
        }
    }

    /// The Revise banner is a square; Study analysis takes the rest of the row, as tall as the banner.
    private var reviseSide: CGFloat { isPortrait ? d(330) : d(420) }

    /// Section headings: Title 2 on a phone (the scaled-down iPad size was smaller than the body text), the scaled size otherwise.
    private var sectionTitleSize: CGFloat { usesPhoneTextSizes ? 22 : d(32) }

    /// A phone-sized width (iPhone, or a very narrow iPad window): the bottom cards stack instead of sitting side by side.
    private var isPhoneWidth: Bool { screenWidth < 600 }

    /// An iPhone turned sideways is wide (so the iPad drawing is used) but only about 400 points tall. Its headings take the phone
    /// sizes too, so Home reads at the same size as every other screen instead of at the larger iPad size.
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// Only an iPhone turned sideways; an iPad keeps its own layout in every window size.
    private var isPhoneLandscape: Bool { UIDevice.current.userInterfaceIdiom == .phone && verticalSizeClass == .compact }
    private var usesPhoneTextSizes: Bool { isPhoneWidth || verticalSizeClass == .compact }

    // MARK: - Body

    var body: some View {
        ScrollViewReader { proxy in
        VStack(alignment: .leading, spacing: 24) {
            // The width of the screen, read from a spacer the content cannot widen
            Color.clear
                .frame(height: 0)
                .onSettledWidth(delay: .milliseconds(60)) { width in
                    // While the screen is first laid out, a passing width far narrower than the window is reported (612 of
                    // 1180 points). Taking it drew the narrow layout for a moment at every launch. A narrow Split View or
                    // Slide Over window is narrow itself, so its real width still passes
                    // Phone margins outside this spacer total 40 pt (16*2 + 4*2); iPad/landscape totals 116 pt (24*2 + 40 + 28).
                    let horizontalPad: CGFloat = width + 40 < 600 || isPhoneLandscape ? 40 : 116
                    guard width + horizontalPad >= max(320, HomeView.startingWidth * 0.6) else { return }
                    // Content that is wider than the screen widens this spacer too; the window itself never grows past its own
                    // width, so the measurement is held to it. Without this a wide row zoomed the whole page, and the zoom stayed
                    let windowDesign = HomeView.liveDesignWidth
                    let measured = windowDesign > 0 ? min(width + horizontalPad, windowDesign) : width + horizontalPad
                    // Ignore minor (< 4 pt) layout rounding / safe-area noise on fixed screens so cards never micro-rescale
                    if !hasMeasured {
                        var noAnimation = Transaction(animation: nil)
                        noAnimation.disablesAnimations = true
                        withTransaction(noAnimation) {
                            if abs(screenWidth - measured) >= 4 { screenWidth = measured }
                            hasMeasured = true
                        }
                        return
                    }
                    guard abs(screenWidth - measured) >= 4 else { return }
                    // Eases to the new layout once, after the sidebar (or a turn of the iPad) has finished moving
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { screenWidth = measured }
                }
            firstScreen
                .id("home_bottom_cards")
        }
        // The page already has 16 points each side on a phone, which is the standard margin; the extra 40 and 28 made a narrow column
        // A phone turned sideways is short of width too, so it gets the phone's slim margin instead of the iPad's 40 and 28
        .padding(.leading, isPhoneWidth || isPhoneLandscape ? 4 : 40)
        .padding(.trailing, isPhoneWidth || isPhoneLandscape ? 4 : 28)
        .padding(.bottom, 48)
        .haptic(.selection, trigger: subject)
        .haptic(.selection, trigger: socialPart)
        .haptic(.selection, trigger: socialBranch)
        .onChange(of: socialPart) { _, _ in
            if !chapters.contains(where: { $0.chapterName == chapterName }) {
                chapterName = ""; chapterQuery = ""; topicQuery = ""; topicEntryID = ""; customTopicText = ""; chosenTopic = nil
            }
        }
        .onChange(of: socialBranch) { _, _ in
            if !chapters.contains(where: { $0.chapterName == chapterName }) {
                chapterName = ""; chapterQuery = ""; topicQuery = ""; topicEntryID = ""; customTopicText = ""; chosenTopic = nil
            }
        }
        .task { restoreSelection() }
        .onChange(of: catalog.isLoaded) { _, loaded in
            if loaded { restoreSelection() }
        }
        .onChange(of: "\(grade)|\(catalog.isLoaded)") { _, _ in
            refreshCoverStateIfNeeded()
        }
        // The tour's guide follows the topic sheet
        .onChange(of: openChapter?.id) { old, new in
            if new != nil { CoachDemo.send(.chapterOpened) } else if old != nil { CoachDemo.send(.chapterClosed) }
        }
        .sheet(item: $openChapter) { chapter in
            chapterSheet(named: chapter.id)
                .navigationTransition(.zoom(sourceID: chapter.id, in: chapterZoom))
                .presentationSizing(.page)
                .presentationCornerRadius(36)
        }
        // Once the Calendar has been opened, the tip about it has nothing left to say
        .onChange(of: calendarDay?.id) { _, day in
            if day != nil { calendarTip.invalidate(reason: .actionPerformed) }
        }
        .sheet(item: $calendarDay) { day in
            StudyCalendarSheet(day: day.id).presentationSizing(.page)
        }
        .sheet(item: $streakDay) { day in
            WeekStudySheet(selected: day.id)
        }
        .onAppear {
            if chapterCovers.isEmpty && catalog.isLoaded { refreshCoverStateIfNeeded() }
            isVisible = true
        }
        .onDisappear { isVisible = false }
        // "Change" on the Timer: show the chosen chapter's topics, so the learner picks another one right away
        .task(id: openTopicsRequest) {
            guard openTopicsRequest else { return }
            // Let the move to Home settle before the sheet rises
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            restoreSelection()
            if let chosenTopic { openChapter = OpenChapter(id: chosenTopic.chapter) }
            openTopicsRequest = false
        }
        .task(id: "\(revisePages.count)-\(isVisible)") {
            // The banner turns to the next page by itself, but only while Home is on screen
            guard isVisible, revisePages.count > 1 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4))
                guard !Task.isCancelled else { return }
                withAnimation(.smooth(duration: 0.6)) { revisePage = (revisePage + 1) % revisePages.count }
            }
        }
        }
    }

    /// Coming back to Home keeps what was chosen.
    private func restoreSelection() {
        guard let chosenTopic, chosenTopic.title == customTopicText else { return }
        subject = chosenTopic.subject == "Science" ? .science : .socialScience
        socialPart = FlashcardLibrary.isInPart(chosenTopic.chapter, part: .two) ? .two : .one
        if let branch = FlashcardLibrary.branch(of: chosenTopic.chapter) { socialBranch = branch }
        chapterName = chosenTopic.chapter
        topicEntryID = subject.rawValue + chosenTopic.chapter + chosenTopic.title
        chapterQuery = chosenTopic.chapter
        topicQuery = chosenTopic.title
    }

    // MARK: - Greeting

    private var greetingHeader: some View {
        VStack(alignment: .leading, spacing: isPhoneWidth ? d(2) : isPhoneLandscape ? d(4) : 0) {
            Text(greeting)
                .foregroundStyle(.white)
            Text(activeProfile.name.isEmpty ? "Driver" : activeProfile.name)
                .foregroundStyle(yellow)
        }
        // On portrait phones scale cleanly relative to screen width above HIG Large Title (34 pt) without clipping.
        .scaledFont(size: isPhoneWidth ? d(74) : isPhoneLandscape ? d(44) : d(58), weight: .semibold)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityElement(children: .combine)
    }

    /// The engineer leans on the session card's top-left edge and points straight down at "Ready for a new session?".
    /// His arm overlaps the card by about a fifth of his height; the greeting above stays clear.
    private var engineerPointing: some View {
        // The picture is 1005 x 985. The ledge he leans on is the straight edge 80.2% of the way down, and his pointing
        // hand hangs below it. Anchored to the card itself, that edge sits exactly on the card's top edge, his left
        // arm starts at the card's left edge, and the fingertip lands just above the title.
        let height = d(170)
        return Image("race_engineer_pointing")
            .resizable()
            .scaledToFit()
            .frame(height: height)
            .shadow(color: .black.opacity(0.35), radius: 12, y: 8)
            .offset(y: -height * 0.802)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: - Weekly Streaks

    /// Seven equal tiles run from the title's leading edge to the card's trailing edge. Each ring is that day's daily
    /// goal; once it is filled the day shows a flame. The line beside the title says what is left today.
    private var weeklyStreaksCard: some View {
        let horizontalPad = isPhoneWidth ? d(32) : d(22)
        let topPad = isPhoneWidth ? d(38) : d(24)
        let bottomPad = isPhoneWidth ? d(38) : d(24)
        return VStack(alignment: .leading, spacing: isPhoneWidth ? d(32) : d(22)) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    streakTitle
                    Spacer(minLength: 8)
                    streakHint
                }
                VStack(alignment: .leading, spacing: isPhoneWidth ? d(12) : 6) {
                    streakTitle
                    streakHint
                }
            }
            HStack(spacing: isPhoneWidth ? 6 : d(16)) {
                ForEach(dayLabels.indices, id: \.self) { index in
                    Button { streakDay = StreakDay(id: weekDate(index)) } label: {
                        streakTile(index)
                    }
                    // The tile is interactive glass, like the back and close buttons: it lifts under a finger and
                    // highlights under a pointer (the glass supplies the press animation, so no extra spring here)
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityHint("Shows what was studied that day")
                }
            }
        }
        .padding(.horizontal, horizontalPad)
        .padding(.top, topPad)
        .padding(.bottom, bottomPad)
        .frame(maxWidth: .infinity)
        .glassCard(cornerRadius: homeCardCornerRadius)
    }

    private var streakMarkerSize: CGFloat {
        let tileWidth = (screenWidth - 116 - d(40) - d(96)) / 7
        return isPhoneWidth ? 42 : min(d(70), 70, tileWidth - 20)
    }

    private var streakTitle: some View {
        (Text("Weekly ").foregroundStyle(.white) + Text("Streaks").foregroundStyle(yellow))
            .scaledFont(size: sectionTitleSize, weight: .semibold)
            .lineLimit(1)
            .fixedSize()
            .accessibilityAddTraits(.isHeader)
    }

    private var streakHint: some View {
        let today = progressManager.goalProgress(on: Date())
        let days = progressManager.streakDays
        let count = days == 1 ? "1-day streak" : "\(days)-day streak"
        let left = GoalText.duration(max(1, today.goal - Int(today.minutes.rounded())))
        let text = today.met ? "\(count) · Today's goal is filled"
            : days > 0 ? "\(count) · \(left) left today"
            : "Study \(left) more to light today's flame"
        return Text(text)
            .scaledFont(size: 15, weight: .medium)
            .foregroundStyle(.white.opacity(0.75))
            .fixedSize(horizontal: false, vertical: true)
    }

    private var todayIndex: Int { Calendar.current.component(.weekday, from: Date()) - 1 }

    /// The date of a day in this week's row (Sunday first)
    private func weekDate(_ index: Int) -> Date {
        let start = Calendar(identifier: .gregorian).dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        return Calendar.current.date(byAdding: .day, value: index, to: start) ?? Date()
    }

    /// The ring fills with that day's study time toward its goal. A filled day is a flame; a day a streak freeze
    /// covered shows a snowflake.
    private func streakTile(_ index: Int) -> some View {
        let date = weekDate(index)
        let isToday = index == todayIndex
        let isFuture = index > todayIndex
        let day = progressManager.goalProgress(on: date)
        let fraction = isFuture ? 0 : min(1, day.minutes / Double(day.goal))
        let done = !isFuture && day.met
        let frozen = !done && progressManager.isFrozen(date)
        let marker = streakMarkerSize
        let name = date.formatted(.dateTime.weekday(.abbreviated))
        let status = done ? "daily goal filled, streak day"
            : frozen ? "kept by a streak freeze"
            : isFuture ? "still to come"
            : "\(Int(day.minutes.rounded())) of \(day.goal) minutes studied"
        let shape = RoundedRectangle(cornerRadius: d(18), style: .continuous)
        let number = date.formatted(.dateTime.day())
        // The weekday sits inside the ring, above the date, on a phone as on iPad (short, three letters, on a phone). Today is picked
        // out in yellow, ring and text, rather than by a box.
        let phoneName = String(name.prefix(3))
        let shownName = isPhoneWidth ? phoneName : name
        let todayColor: Color = isToday ? yellow : .white
        return VStack(spacing: 0) {
            Group {
                if done {
                    StreakFlame(letter: number, size: marker, caption: shownName)
                } else {
                    ZStack {
                        // No label of its own: this style draws one in the middle even when hidden. The tile speaks for the ring
                        Gauge(value: fraction) { EmptyView() }
                            .gaugeStyle(.accessoryCircularCapacity)
                            .tint(frozen ? .cyan : isPhoneWidth ? (isToday ? yellow : .white) : fraction > 0 ? yellow : .white)
                            // The system draws this gauge at one size; it is scaled to fit the tile
                            .scaleEffect(marker / 58)
                        VStack(spacing: 0) {
                            Text(shownName)
                                .scaledFont(size: isPhoneWidth ? 10 : marker * 0.17, weight: isToday ? .bold : .medium, maxScale: 1.15)
                                .foregroundStyle(isToday ? yellow : .white.opacity(0.75))
                            if frozen {
                                Image(systemName: "snowflake")
                                    .font(.system(size: marker * 0.26, weight: .bold))
                                    .foregroundStyle(.cyan)
                            } else {
                                Text(number)
                                    .scaledFont(size: isPhoneWidth ? 14 : marker * 0.26, weight: isToday && isPhoneWidth ? .bold : .semibold, maxScale: 1.15)
                                    .foregroundStyle(isPhoneWidth ? todayColor : .white)
                            }
                        }
                        .lineLimit(1)
                        .frame(width: marker * 0.68)
                        .minimumScaleFactor(0.7)
                    }
                }
            }
            .frame(width: marker, height: marker)
            // The day is a circle of its own, the shape of its ring: interactive glass, like the back and close buttons
            .padding(4)
            .litmusGlass(interactive: true, in: Circle())
            .overlay { if isToday && !isPhoneWidth { Circle().strokeBorder(yellow, lineWidth: 1.5) } }
        }
        .opacity(isFuture ? 0.5 : 1)
        .frame(maxWidth: .infinity)
        .contentShape(shape)
        .contentShape(.hoverEffect, Circle())
        .animation(AppMotionSystem.smooth, value: done)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(date.formatted(.dateTime.weekday(.wide).day().month(.wide))), \(status)\(isToday ? ", today" : "")")
    }

    // MARK: - Ready for the session?

    private struct TopicEntry: Identifiable {
        let topic: NCERTTopic
        let chapter: ChapterData
        let subject: Subject
        var id: String { subject.rawValue + chapter.chapterName + topic.title }
    }

    private func chapters(in subject: Subject) -> [ChapterData] {
        switch subject {
        case .science:
            return catalog.chapters(forGrade: grade, subject: "Science")
        case .socialScience:
            var seen = Set<String>()
            return catalog.socialBranches
                .flatMap { catalog.chapters(forGrade: grade, subject: "Social Science", branch: $0) }
                .filter { seen.insert($0.chapterName).inserted }
        }
    }

    /// Which topic is chosen (so topics with the same title in different chapters stay apart)
    private var topicEntries: [TopicEntry] {
        if let chapter = chapters(in: subject).first(where: { $0.chapterName == chapterName }) {
            return catalog.topics(forChapter: chapter).map { TopicEntry(topic: $0, chapter: chapter, subject: subject) }
        }
        return chapters(in: subject).flatMap { chapter in
            catalog.topics(forChapter: chapter).map { TopicEntry(topic: $0, chapter: chapter, subject: subject) }
        }
    }

    /// Chapters matching what was typed, the chosen subject first.
    private var chapterSuggestions: [(chapter: ChapterData, subject: Subject)] {
        let query = chapterQuery.trimmingCharacters(in: .whitespaces)
        guard focusedField == .chapter, query != chapterName else { return [] }
        let ordered = [subject] + Subject.allCases.filter { $0 != subject }
        return ordered
            .flatMap { s in chapters(in: s).map { (chapter: $0, subject: s) } }
            .filter { query.isEmpty || $0.chapter.chapterName.localizedCaseInsensitiveContains(query) }
            .prefix(7).map { $0 }
    }

    /// Topics matching what was typed: inside the chosen chapter, or across the grade when none is chosen.
    private var topicSuggestions: [TopicEntry] {
        let query = topicQuery.trimmingCharacters(in: .whitespaces)
        guard focusedField == .topic, query != customTopicText else { return [] }
        let pool: [TopicEntry]
        if chapterName.isEmpty {
            guard !query.isEmpty else { return [] }
            let ordered = [subject] + Subject.allCases.filter { $0 != subject }
            pool = ordered.flatMap { s in
                chapters(in: s).flatMap { chapter in catalog.topics(forChapter: chapter).map { TopicEntry(topic: $0, chapter: chapter, subject: s) } }
            }
        } else {
            pool = topicEntries
        }
        return pool.filter { query.isEmpty || $0.topic.title.localizedCaseInsensitiveContains(query) }.prefix(7).map { $0 }
    }

    private func choose(chapter: ChapterData, in newSubject: Subject, thenTopic: Bool = true) {
        subject = newSubject
        if chapterName != chapter.chapterName {
            customTopicText = ""; chosenTopic = nil; topicEntryID = ""; topicQuery = ""
        }
        chapterName = chapter.chapterName
        chapterQuery = chapter.chapterName
        focusedField = thenTopic ? .topic : nil
    }

    /// Choosing a topic also fills in its chapter and subject.
    private func choose(_ entry: TopicEntry) {
        subject = entry.subject
        chapterName = entry.chapter.chapterName
        chapterQuery = entry.chapter.chapterName
        topicQuery = entry.topic.title
        topicEntryID = entry.id
        customTopicText = entry.topic.title
        chosenTopic = entry.topic
        focusedField = nil
    }

    private var chapterPick: Binding<String> {
        Binding(get: { chapterName }, set: { name in
            if let chapter = chapters(in: subject).first(where: { $0.chapterName == name }) { choose(chapter: chapter, in: subject, thenTopic: false) }
        })
    }

    private var topicPick: Binding<String> {
        Binding(get: { topicEntryID }, set: { id in
            if let entry = topicEntries.first(where: { $0.id == id }) { choose(entry) }
        })
    }

    private var subjectBinding: Binding<Subject> {
        Binding(get: { subject }, set: { newValue in
            withAnimation(reduceMotion ? nil : AppMotionSystem.snappy) {
                subject = newValue
                if !chapters(in: newValue).contains(where: { $0.chapterName == chapterName }) {
                    chapterName = ""; chapterQuery = ""; topicQuery = ""; topicEntryID = ""; customTopicText = ""; chosenTopic = nil
                }
            }
        })
    }

    private var chapterTitle: some View {
        Text("Choose a Chapter")
            .scaledFont(size: sectionTitleSize, weight: .semibold)
            .foregroundStyle(.white)
    }

    private func subjectPicker(width: CGFloat?) -> some View {
        Picker("Subject", selection: subjectBinding) {
            ForEach(Subject.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .frame(width: width)
    }

    // MARK: - Chapters

    private var chapterSection: some View {
        // Sideways on a phone the title, search field and shelf keep the gaps they have upright
        VStack(alignment: .leading, spacing: isPhoneLandscape ? d(7.5) : d(16)) {
            if isPhoneWidth {
                // A phone: the picker takes the width its words need, on the title's row when both fit and on a row of
                // its own when they do not, so "Social Science" is never cut short
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: d(20)) {
                        chapterTitle.lineLimit(1)
                        Spacer(minLength: 0)
                        subjectPicker(width: nil).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        chapterTitle.lineLimit(1)
                        subjectPicker(width: nil)
                    }
                }
            } else {
                HStack(alignment: .center, spacing: d(20)) {
                    chapterTitle
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .layoutPriority(1)
                    Spacer(minLength: 0)
                    subjectPicker(width: d(330))
                }
            }
            // Wide screens keep the search field and the book picker on one row. A phone has no room for both (the four
            // Class 10 books made the row wider than the screen, which widened the whole page), so the picker gets its own row
            Group {
                if isPhoneWidth {
                    VStack(alignment: .leading, spacing: 12) {
                        chapterSearchField
                        socialBookPicker(partWidth: nil, branchWidth: nil)
                    }
                } else {
                    HStack(alignment: .center, spacing: d(16)) {
                        chapterSearchField
                        Spacer(minLength: 0)
                        socialBookPicker(
                            partWidth: d(330),
                            branchWidth: isPortrait ? min(d(440), max(360, screenWidth - 116 - 190 - d(24))) : d(480)
                        )
                    }
                    // Keep the row height invariant when toggling Science <-> Social Science so the shelf stays rock-solid.
                    .frame(minHeight: 38, alignment: .center)
                }
            }
            let all = chapters
            let term = chapterSearch.trimmingCharacters(in: .whitespaces)
            let list = term.isEmpty ? all : all.filter { $0.chapterName.localizedCaseInsensitiveContains(term) }
            let tileSide = chapterTileSide
            let innerRadius = chapterCardCornerRadius
            // The gap between tiles equals the bezel around them, so the spacing reads as one even rhythm (HIG: consistent spacing)
            let glassPadding = isPhoneWidth ? min(max(innerRadius * 0.52, 10), 16) : chapterTileSpacing
            let outerRadius = innerRadius + glassPadding
            // The glass dock is the width of the screen's content, with a uniform concentric bezel around the scrolling tiles
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: chapterTileSpacing) {
                    ForEach(Array(list.enumerated()), id: \.element.chapterName) { index, chapter in
                        // Numbered by its place among all the chapters: counted among search results, Chapter 9 read "CH 01"
                        chapterCard(chapter, number: (all.firstIndex { $0.chapterName == chapter.chapterName } ?? index) + 1)
                    }
                }
                .scrollTargetLayout()
            }
            .frame(height: tileSide)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                if abs(shelfWidth - width) >= 1 { shelfWidth = width }
            }
            .clipShape(RoundedRectangle(cornerRadius: innerRadius, style: .continuous))
            // Rebuilt once the chapters have loaded: a row first drawn empty stayed empty
            .id("\(subject.rawValue)-\(showsPartPicker ? socialPart.rawValue : "")-\(showsBranchPicker ? socialBranch.rawValue : "")-\(catalog.isLoaded)")
            .scrollTargetBehavior(.viewAligned)
            .padding(glassPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Sweet-spot concentric geometry: outerRadius = innerRadius + glassPadding (clamped 10–16 pt)
            .litmusGlassBackdrop(clear: true, in: RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
            .coachTarget(.chapters, cornerRadius: outerRadius)
            .overlay {
                if list.isEmpty && catalog.isLoaded {
                    Text("No chapters match \u{201C}\(term)\u{201D}")
                        .font(.headline).foregroundStyle(.white.opacity(0.7))
                }
            }

        }
    }

    private var chapterSearchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.subheadline).foregroundStyle(.secondary)
            TextField("Search", text: $chapterSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !chapterSearch.isEmpty {
                Button {
                    withAnimation(reduceMotion ? nil : AppMotionSystem.snappy) { chapterSearch = "" }
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel("Clear search")
            }
        }
        .animation(reduceMotion ? nil : AppMotionSystem.snappy, value: chapterSearch.isEmpty)
        .padding(.horizontal, 12)
        // Grows with larger text instead of squeezing it
        .padding(.vertical, 6)
        .frame(width: 190)
        .frame(minHeight: 36)
        .litmusGlass(in: Capsule())
    }

    /// Class 9 picks one of two books, Class 10 one of four. A nil width fills the row it is given.
    @ViewBuilder
    private func socialBookPicker(partWidth: CGFloat?, branchWidth: CGFloat?) -> some View {
        if showsPartPicker {
            Picker("Book", selection: $socialPart) {
                ForEach(SocialPart.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: partWidth == nil ? .infinity : nil)
            .frame(width: partWidth, height: 36)
            .transaction { $0.animation = nil }
        }
        if showsBranchPicker {
            Picker("Book", selection: $socialBranch) {
                ForEach(SocialBranch.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: branchWidth == nil ? .infinity : nil)
            .frame(width: branchWidth, height: 36)
            .transaction { $0.animation = nil }
        }
    }

    private func chapterCard(_ chapter: ChapterData, number: Int) -> some View {
        let reduce = reduceMotion
        let selected = chapter.chapterName == chapterName
        let cover = chapterCovers[chapter.chapterName]
        let titled = DeckChapter.coverHasTitle(chapter.chapterName)
        let side = chapterTileSide
        let width = side
        let f = chapterTileFactor
        let shape = RoundedRectangle(cornerRadius: chapterCardCornerRadius, style: .continuous)
        return Button {
            withAnimation(reduce ? .easeInOut(duration: 0.2) : .smooth(duration: 0.25)) { choose(chapter: chapter, in: subject, thenTopic: false) }
            openChapter = OpenChapter(id: chapter.chapterName)
        } label: {
            ZStack(alignment: .bottomLeading) {
                if let cover, titled {
                    Image(cover).resizable().scaledToFill()
                } else if let cover {
                    // A textbook diagram, shown whole on a light page
                    Color(red: 238/255, green: 242/255, blue: 250/255)
                    Image(cover).resizable().scaledToFit().padding(d(20) * f).padding(.bottom, d(40) * f)
                } else {
                    LinearGradient(colors: [Color(red: 70/255, green: 24/255, blue: 30/255), Color(red: 18/255, green: 18/255, blue: 24/255)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "book.closed.fill")
                        .font(.system(size: d(70) * f))
                        .foregroundStyle(.white.opacity(0.18))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.bottom, d(30) * f)
                }
                // A soft shade behind the chapter number and topic count, so they read on any picture
                LinearGradient(colors: [.black.opacity(0.5), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.28))
                if !titled {
                    LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
                    Text(chapter.chapterName)
                        .scaledFont(size: d(22) * f, weight: .semibold)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .padding((isPhoneWidth ? d(14) : d(12)) * f)
                }
            }
            .frame(width: width, height: side)
            .clipShape(shape)
            .overlay(alignment: .top) {
                HStack {
                    Text(String(format: "CH %02d", number))
                    Spacer()
                    Text("\(catalog.topics(forChapter: chapter).count) Topics")
                }
                // On an iPhone the cards are smaller than the "Chapter N" pill in their cover art, so the labels are a little
                // smaller there and keep clear of it (iPad is unchanged)
                // These sit on the cover art, either side of its "Chapter N" pill, so they grow only as far as that allows. The
                // whole count is also in the card's VoiceOver label
                .scaledFont(size: d(isPhoneWidth ? 12 : 14) * f, weight: .medium, maxScale: 1.0)
                .foregroundStyle(.white)
                .padding((isPhoneWidth ? d(14) : d(12)) * f)
                .shadow(color: .black.opacity(0.6), radius: 4)
            }
            .overlay(shape.stroke(Color.white.opacity(0.12), lineWidth: 1))
            // The whole card (labels and outline included) is the zoom source, so nothing is left behind when it lifts
            .matchedTransitionSource(id: chapter.chapterName, in: chapterZoom) { $0.clipShape(shape) }
            .contentShape(shape)
        }
        .buttonStyle(.cardPressSpring)
        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
            content
                .opacity(reduce || phase.isIdentity ? 1 : 0.88)
                .scaleEffect(reduce || phase.isIdentity ? 1 : 0.97)
        }
        .accessibilityLabel("\(chapter.chapterName), \(catalog.topics(forChapter: chapter).count) topics")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - Chapter sheet: one tap on a topic chooses it and moves on to the timer

    private func chapterSheet(named name: String) -> some View {
        let entries = topicEntries
        return TopicPickerSheet(
            chapterName: name,
            items: entries.map { TopicPickerSheet.Item(id: $0.id, title: $0.topic.title) },
            style: .tapToContinue,
            onChoose: { id in
                guard let entry = entries.first(where: { $0.id == id }) else { return }
                choose(entry)
                openChapter = nil
                // On the next turn, when the chosen topic has reached the app shell
                Task { @MainActor in
                    onStartLap()
                    CoachDemo.send(.topicPicked)
                }
            },
            onClose: { openChapter = nil }
        )
    }

    // MARK: - Continue where you left off

    private var continueSection: some View {
        let open = progressManager.incompleteSession
        return HStack(alignment: .center, spacing: isPhoneWidth ? d(28) : d(20)) {
            VStack(alignment: .leading, spacing: isPhoneWidth ? d(12) : d(8)) {
                Text("Continue where you left off")
                    .scaledFont(size: sectionTitleSize, weight: .semibold)
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if let open {
                    Text(open.topic)
                        .scaledFont(size: d(22), weight: .medium)
                        .foregroundStyle(yellow)
                        // A long topic wraps in full instead of ending in an ellipsis
                        .fixedSize(horizontal: false, vertical: true)
                    Text(open.focusDone ? "Explain it to finish this session." : "The focus session was not finished.")
                        .scaledFont(size: d(17))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button { continueSession() } label: {
                Text("Start")
                    .scaledFont(size: d(18), weight: .semibold)
                    .frame(minWidth: d(146) - 40, minHeight: d(70) - 28)
            }
            .litmusProminentGlassButton()
            .buttonBorderShape(.capsule)
            .controlSize(.extraLarge)
            .tint(AppTheme.accent)
            .anchorPreference(key: StartButtonBoundsKey.self, value: .bounds) { $0 }
        }
        .padding(.horizontal, isPhoneWidth ? d(32) : d(22))
        .padding(.vertical, isPhoneWidth ? d(30) : d(20))
        .frame(maxWidth: .infinity)
        .glassCard(cornerRadius: homeCardCornerRadius)
    }

    /// Start: back to the unfinished topic, at the explanation when its focus time is done, else at the timer.
    private func continueSession() {
        guard let open = progressManager.incompleteSession else { return }
        let catalog = CurriculumCatalog.shared
        let all = catalog.allChapters.flatMap { catalog.topics(forChapter: $0) }
        guard let topic = all.first(where: { $0.title == open.topic && $0.chapter == open.chapter })
            ?? all.first(where: { $0.title == open.topic }) else { return }
        chosenTopic = topic
        customTopicText = topic.title
        Task { @MainActor in if open.focusDone { onContinueExplain() } else { onStartLap() } }
    }

    // MARK: - Revise
    // Each page is a chapter with an NCERT textbook diagram, so the card shows something to revise.

    private struct RevisePage: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let image: String?
        /// Where tapping it goes: the deck of this chapter
        var chapter = ""
        var subject = "Science"
    }

    /// Finished topics, newest first. Empty until a session is finished, and then Home has no Revise tile.
    private var revisePages: [RevisePage] {
        guard progressManager.hasFinishedSession else { return [] }
        let recent = progressManager.finishedSessions()
        // One page per chapter: several topics of the same chapter would show the same chapter again and again
        var seen = Set<String>()
        let distinct = recent.filter { seen.insert("\($0.subject)|\($0.chapter)").inserted }
        if distinct.isEmpty { return [RevisePage(id: "flashcards", title: "Flashcards", subtitle: "", image: nil)] }
        return distinct.map { record in
            RevisePage(id: record.id.uuidString, title: record.topic, subtitle: "\(record.chapter) · \(dayLabel(for: record.date))", image: chapterCovers[record.chapter] ?? reviseChapters.first?.coverImage, chapter: record.chapter, subject: record.subject.isEmpty ? "Science" : record.subject)
        }
    }

    private func dayLabel(for date: Date) -> String {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: date), to: Calendar.current.startOfDay(for: Date())).day ?? 0
        switch days {
        case 0: return "today"
        case 1: return "yesterday"
        default: return "\(days) days ago"
        }
    }

    /// A square banner: the chapter's cover picture fills it edge to edge, REVISE on the lower part, page dots under it.
    private var reviseCard: some View {
        let pages = revisePages
        return Button {
            if let page = pages.indices.contains(revisePage) ? pages[revisePage] : pages.first, !page.chapter.isEmpty { onNavigateToRevise?(page.chapter, page.subject) }
        } label: {
            VStack(spacing: 0) {
                TabView(selection: $revisePage) {
                    ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                        revisePage(title: page.title, subtitle: page.subtitle, image: page.image).tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .indexViewStyle(.page(backgroundDisplayMode: .always))
            }
            .overlay(alignment: .bottom) {
                // REVISE sits low on the cover, just above the page dots, on a blur of its own
                reviseWord
                    .padding(.horizontal, d(18)).padding(.vertical, d(4))
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, d(44))
                    .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(red: 0.07, green: 0.07, blue: 0.08))
            .clipShape(RoundedRectangle(cornerRadius: d(26), style: .continuous))
            .shadow(color: .black.opacity(0.3), radius: 14, y: 8)
        }
        .buttonStyle(.cardPressSpring)
        .onChange(of: pages.count) { _, count in if revisePage >= count { revisePage = 0 } }
        .accessibilityLabel("Revise flashcards")
    }

    /// REVISE in a clean light-to-warm face with a soft shadow.
    private var reviseWord: some View {
        Text("REVISE")
            .scaledFont(size: d(30), weight: .heavy)
            .tracking(3)
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
    }

    private func revisePage(title: String, subtitle: String, image: String?) -> some View {
        Group {
            if let image {
                // The cover fills the whole banner
                Color.clear.overlay(alignment: .bottom) { Image(image).resizable().scaledToFill() }
                    .clipped()
                    .accessibilityHidden(true)
            } else {
                VStack(spacing: 6) {
                    Text(title)
                        .scaledFont(size: 30, weight: .bold)
                        .foregroundStyle(Color.white.opacity(0.92))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 14)
                        .padding(.top, 22)
                    Image(systemName: "rectangle.stack.fill")
                        .font(.system(size: 90))
                        .foregroundStyle(Color(red: 0.25, green: 0.4, blue: 0.8).opacity(0.5))
                        .frame(maxHeight: .infinity)
                        .padding(.bottom, 110)
                }
            }
        }
    }

    // MARK: - Study activity (heatmap)

    private var studyAnalysisCard: some View {
        let heatmap = ActivityHeatmap(progress: progressManager) { calendarDay = CalendarDay(id: $0) }
        let heatSection = VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "square.grid.3x3.fill")
                    .font(.system(size: isPhoneWidth ? 20 : d(28), weight: .bold))
                    .foregroundStyle(Color(red: 61/255, green: 224/255, blue: 90/255))
                let title = Text("Study activity")
                    .scaledFont(size: sectionTitleSize, weight: .semibold)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                // Says the card opens something
                let chevron = Image(systemName: "chevron.right")
                    .font(.system(size: d(18), weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                let caption = Text("Concepts explained each day")
                    .scaledFont(size: 13, weight: .medium)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
                // The caption sits beside the title, or under it where the card is narrow
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        title.fixedSize()
                        chevron
                        Spacer(minLength: 8)
                        caption.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            title.minimumScaleFactor(0.6)
                            chevron
                        }
                        caption.minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            heatmap
            HeatLegend()
        }
        return heatSection
            .frame(maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, isPhoneWidth ? d(32) : d(22))
        .padding(.vertical, isPhoneWidth ? d(32) : d(22))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassCard(cornerRadius: homeCardCornerRadius)
        // A tap anywhere on the card opens the calendar; sliding across the squares still scrolls the year
        .contentShape(RoundedRectangle(cornerRadius: homeCardCornerRadius, style: .continuous))
        .onTapGesture { calendarDay = CalendarDay(id: Date()) }
        .accessibilityAction(named: "Open Calendar") { calendarDay = CalendarDay(id: Date()) }
    }

    /// Today's goal at the top of Home, where it is seen first
    private var dailyGoalCard: some View {
        dailyGoalTile
            .frame(maxHeight: .infinity)
            .glassCard(cornerRadius: homeCardCornerRadius)
    }

    /// Today's study time against the goal set in About You
    private var dailyGoalTile: some View {
        let goal = max(dailyGoal, 1)
        let studied = progressManager.studiedMinutesToday
        let fraction = min(1, studied / Double(goal))
        let percent = Int((fraction * 100).rounded())
        let summary = "\(GoalText.duration(Int(studied.rounded()))) of \(GoalText.duration(goal))"
        let bar = GoalBar(fraction: fraction)
        // Headed like Study activity: the icon and title on the left, the time studied on the right, then the progress
        return VStack(alignment: .leading, spacing: isPhoneWidth ? 16 : d(10)) {
            HStack(spacing: 12) {
                Image(systemName: "target")
                    .font(.system(size: usesPhoneTextSizes ? 26 : d(28), weight: .bold))
                    .foregroundStyle(AppTheme.goalColor(fraction))
                // On a phone the type follows the HIG scale: a 28 pt title, the 17 pt body size for the time studied, and the
                // percentage as the figure of the tile
                Text("Daily goal")
                    .scaledFont(size: usesPhoneTextSizes ? 28 : d(32), weight: .semibold)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text(summary)
                    .scaledFont(size: usesPhoneTextSizes ? 17 : 15, weight: .medium)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            HStack(spacing: 18) {
                Text("\(percent)%")
                    .scaledFont(size: usesPhoneTextSizes ? 44 : d(36), weight: .bold)
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                    .fixedSize()
                bar
            }
        }
        .padding(.horizontal, isPhoneWidth ? d(32) : d(20))
        .padding(.vertical, isPhoneWidth ? d(32) : d(20))
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Daily goal, \(percent) percent, \(summary)")
    }

    private static func loadCoverState(forGrade grade: String) -> (reviseChapters: [DeckChapter], covers: [String: String]) {
        let science = FlashcardLibrary.chapters(subject: "Science", grade: grade)
        let social = FlashcardLibrary.chapters(subject: "Social Science", grade: grade)
        let covers = Dictionary(uniqueKeysWithValues: (science + social).compactMap { chapter in
            chapter.coverImage.map { (chapter.title, $0) }
        })
        return (science.filter { $0.coverImage != nil }, covers)
    }

    private func refreshCoverStateIfNeeded() {
        guard catalog.isLoaded else { return }
        let loaded = Self.loadCoverState(forGrade: grade)
        reviseChapters = loaded.reviseChapters
        chapterCovers = loaded.covers
    }
}

private struct StartButtonBoundsKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

private extension View {
    /// A tile in the system's Liquid Glass (regular variant), with the system's own edge and highlights.
    func glassCard(cornerRadius: CGFloat) -> some View {
        litmusGlass(in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
