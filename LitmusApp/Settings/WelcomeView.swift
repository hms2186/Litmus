import SwiftUI
import UIKit

/// Setting up a learner, at first launch and from Add Profile: the race engineer introduces himself a letter at a time, then the
/// name (with the profile picture chosen under it), the class and the daily study time are asked, with a beat before the last.
/// An iPad shows it as a card over the whole screen, with the words and their button on the left and him on the right: waving
/// beside the greeting, wondering about the name, pointing at the class and the time, arms folded for the beat. An iPhone shows
/// it in the system's own sheet, with him on the first screen only: there each question is at the top, its choices fill the room
/// under it and Continue is held at the bottom. The question
/// and its choices stay put while the student is typing or choosing. On its side the lines close up so the choices still fit,
/// and Continue steps aside while the name is being typed.
/// Whoever presents it saves the answers: `MainTabView` the first time, the profile picker for another learner.
struct WelcomeView: View {
    /// The answers, when the last "Continue" is pressed.
    var onGetStarted: (_ name: String, _ avatar: Int, _ monogramSeed: Int, _ grade: Int, _ dailyMinutes: Int) -> Void = { _, _, _, _, _ in }
    /// The progress kept in iCloud was restored instead, so there is nothing to set up.
    var onRestored: () -> Void = {}
    /// Set when another learner is being added: Back on the first screen leaves, and iCloud is not offered.
    var onCancel: (() -> Void)? = nil
    /// Shown in the system's own sheet (iPhone): the sheet is the card, so none is drawn inside it
    var asSheet = false

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.appReduceMotion) private var appReduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.launchSplashVisible) private var splashVisible
    /// A learner reinstalling Litmus is offered the progress kept in their iCloud before setup begins
    @ObservedObject private var cloudBackup = CloudBackup.shared

    @State private var step = 0
    @State private var studentName = ""
    @State private var selectedGrade: Int? = nil
    @State private var dailyMinutes: Int = 30
    /// The picture tapped on the name step; until then it follows the name (see `shownAvatar`)
    @State private var chosenAvatar: Int? = nil
    @State private var monogramSeed = Int.random(in: 0..<1000)
    /// Classic pictures to offer, new each time setup opens: an iPhone's larger grid shows six, an iPad's four
    @State private var classicPicks = Array(ProfileAvatar.classicChoices.shuffled().prefix(6))
    /// The picture marked in Add Profile before a name is typed: one of the characters
    @State private var spareCharacter = [4, 7, 11].randomElement() ?? 4
    @State private var showAllAvatars = false
    /// The short "Great!" between the grade and the daily time
    @State private var isShowingReaction = false
    @State private var reactionTask: Task<Void, Never>?
    @State private var reactionSpot: CGRect = .zero
    @FocusState private var isNameFieldFocused: Bool

    /// Letters of the greeting shown so far, counted across the title and then the introduction
    @State private var typed = 0
    /// Measured on the card: the room kept for him when he stands centre stage, and the height of what he points at
    @State private var greetingSpot: CGRect = .zero
    @State private var classesY: CGFloat = 0
    @State private var wheelY: CGFloat = 0
    /// An iPhone held upright: where the question ends, which is where his room begins
    @State private var questionsBottom: CGFloat = 0

    /// Greeting, name and picture, class, daily study time
    private static let stepCount = 4
    private static let title = "Welcome to Litmus"
    private static let introduction = "I’m your race engineer. We’ll break chapters into focused study stints and test what you can explain out loud."
    private static let space = "stage"
    private static let nameField = "nameField"
    /// How much of the card's width he takes beside the greeting, on an iPhone on its side
    private static let sideShare: CGFloat = 0.34
    /// Room above Continue on top of the stack's own spacing, so it stands apart from what it confirms
    private static let buttonGap: CGFloat = 16

    private var reduceMotion: Bool { systemReduceMotion || appReduceMotion }
    private var isCompact: Bool { sizeClass == .compact }
    /// Narrow and tall (an iPhone held upright): the question takes the full width and he stands under it, not beside it
    private var isStacked: Bool { isCompact && heightClass == .regular }
    /// An iPhone on its side: too short for him to stand under the greeting, so he stands beside it
    private var isSideways: Bool { heightClass == .compact }
    /// An iPad's card with width to spare: he stands beside the greeting's words, as he does beside the questions
    private var greetsBeside: Bool { !asSheet && !isStacked }
    private var trimmedName: String { studentName.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// The picture shown as chosen, which is the one saved: their tap, else their initials once there is a name
    private var shownAvatar: Int {
        chosenAvatar ?? (trimmedName.isEmpty ? (onCancel == nil ? 0 : spareCharacter) : ProfileAvatar.monogram)
    }

    var body: some View {
        GeometryReader { geo in
            // The same card as the setup screens: its size, fill, hairline and shadow. A sheet brings its own
            let width = asSheet ? geo.size.width : max(0, min(960, geo.size.width - (isCompact ? 32 : 48)))
            let height = asSheet ? geo.size.height : max(0, min(isCompact ? 780 : 620, geo.size.height - (isCompact ? 16 : 48)))
            let shape = RoundedRectangle(cornerRadius: asSheet ? 0 : 32, style: .continuous)
            ZStack {
                shape
                    .fill(asSheet ? Color.clear : Color(red: 22/255, green: 22/255, blue: 25/255).opacity(0.96))
                    .overlay(shape.stroke(Color.white.opacity(asSheet ? 0 : 0.12), lineWidth: 1))
                    .shadow(color: .black.opacity(asSheet ? 0 : 0.60), radius: 30, y: 12)
                    .contentShape(shape)
                    // A tap on the card finishes the greeting, or puts the keyboard away
                    .onTapGesture {
                        if step == 0 { finishTyping() } else { isNameFieldFocused = false }
                    }

                VStack(spacing: 0) {
                    header
                    stage(cardWidth: width)
                        .padding(.bottom, 16)
                }
                .frame(width: width, height: height)
                .clipShape(shape)
            }
            .frame(width: width, height: height)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        // An iPad's keyboard slides over the card instead of squashing it, so nothing jumps while typing. In the iPhone
        // sheet, Continue rides above it
        .ignoresSafeArea(.keyboard, edges: asSheet ? [] : .bottom)
        .background {
            if !asSheet {
                ZStack {
                    Color(red: 14/255, green: 14/255, blue: 16/255)
                    SplashBackdrop()
                }
                .ignoresSafeArea()
            }
        }
        // Full height; first-time setup cannot be swiped away half done, Add Profile can
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .interactiveDismissDisabled(onCancel == nil)
        .preferredColorScheme(.dark)
        .fontDesign(.default)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .haptic(.impact(weight: .medium), trigger: step)
        // Held until the launch animation is gone, so the greeting is not typed out behind it
        .task(id: splashVisible) {
            guard !splashVisible else { return }
            await typeGreeting()
        }
        // Long enough for any first and last name
        .onChange(of: studentName) { _, new in if new.count > 30 { studentName = String(new.prefix(30)) } }
        .alert("Welcome back", isPresented: restoreOffer) {
            Button("Restore") { if CloudBackup.shared.restore() { onRestored() } }
            Button("Start Fresh", role: .cancel) {}
        } message: {
            Text("Litmus found progress saved in your iCloud. Restore it?")
        }
        .sheet(isPresented: $showAllAvatars) {
            AvatarPicker(selection: Binding(get: { shownAvatar }, set: { chosenAvatar = $0 }), name: trimmedName, monogramSeed: monogramSeed)
        }
        .onDisappear { reactionTask?.cancel() }
    }

    private var restoreOffer: Binding<Bool> {
        Binding(get: { onCancel == nil && !splashVisible && step == 0 && cloudBackup.offer != nil }, set: { _ in })
    }

    // MARK: - Header

    /// Back on the left and an empty square of the same size on the right, so the progress bar sits dead centre.
    private var header: some View {
        // No Back during the short beat, which moves on by itself
        let canGoBack = !isShowingReaction && (step > 0 || onCancel != nil)
        return HStack(spacing: 0) {
            Button { if step == 0 { onCancel?() } else { go(to: step - 1) } } label: {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 32, height: 32)
            }
            .litmusGlassButton()
            .buttonBorderShape(.circle)
            .tint(.white)
            .frame(width: 44, height: 44)
            .opacity(canGoBack ? 1 : 0)
            .disabled(!canGoBack)
            .accessibilityHidden(!canGoBack)
            .accessibilityLabel("Back")

            Spacer(minLength: 12)

            ProgressView(value: Double(step + 1), total: Double(Self.stepCount))
                .progressViewStyle(.linear)
                .tint(.blue)
                .frame(maxWidth: 160)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: step)
                .accessibilityLabel("Step \(step + 1) of \(Self.stepCount)")

            Spacer(minLength: 12)

            Color.clear
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
    }

    // MARK: - Stage

    /// The words and controls, with the engineer drawn over them.
    private func stage(cardWidth: CGFloat) -> some View {
        // An iPad held upright: the form is narrowed, which leaves him the room to stand much larger
        let isUpright = !isCompact && cardWidth < 860
        let margin: CGFloat = isCompact ? 18 : isUpright ? 28 : 40
        // With nobody beside it (iPhone) the column takes the sheet's width, kept readable when the phone is on its side
        let columnWidth = asSheet ? max(min(cardWidth - margin * 2, 460), 0)
            : isStacked ? max(cardWidth - margin * 2, 0)
            : isCompact ? max(cardWidth * 0.54, 0)
            : isUpright ? max(290, cardWidth * 0.4)
            : min(460, cardWidth * 0.56)
        return GeometryReader { area in
            ZStack(alignment: .topLeading) {
                Group {
                    if isShowingReaction {
                        reaction
                    } else if step == 0 && greetsBeside {
                        greetingColumn(columnWidth: columnWidth, margin: margin)
                    } else if step == 0 {
                        greeting(sideRoom: isSideways ? area.size.width * Self.sideShare : 0)
                    } else if asSheet {
                        phoneQuestion(columnWidth: columnWidth)
                            .id(step)
                    } else {
                        questions(columnWidth: columnWidth, margin: margin)
                            // Each question starts from its own top
                            .id(step)
                    }
                }
                .frame(width: area.size.width, height: area.size.height)

                engineer(in: area.size, columnEdge: margin + columnWidth)
            }
            .coordinateSpace(.named(Self.space))
        }
    }

    /// How he stands. Nested, so it does not collide with the Explain screen's `EngineerPose`.
    nonisolated enum EngineerPose: Equatable {
        case waving, curious, pointing, foldedArms
    }

    /// Where he stands. Each place is fixed; he fades between them and never slides.
    private enum Placement {
        case greeting, name, grade, reaction, dailyTime
    }

    private var placement: Placement {
        if isShowingReaction { return .reaction }
        return switch step {
        case 0: .greeting
        case 1: .name
        case 2: .grade
        default: .dailyTime
        }
    }

    private var pose: EngineerPose {
        switch placement {
        case .greeting: .waving
        case .name: .curious
        case .grade: .pointing
        case .reaction: .foldedArms
        case .dailyTime: .pointing
        }
    }

    private func engineer(in area: CGSize, columnEdge: CGFloat) -> some View {
        let place = placement
        let asking = place == .name || place == .grade || place == .dailyTime
        // Beside the greeting he has the name question's place, so pressing Get Started changes his pose and not his spot
        let midHeight = place == .name || (place == .greeting && greetsBeside)
        let beside = (asking && !isStacked) || (place == .greeting && greetsBeside)
        let below = asking && isStacked
        // Sideways his place beside the greeting is worked out, not measured, so turning the phone cannot leave it stale
        let sideSpot = CGRect(x: area.width * (1 - Self.sideShare) - 12, y: 0,
                              width: area.width * Self.sideShare, height: max(0, area.height - 8))
        let spot = below ? CGRect(x: 0, y: questionsBottom, width: area.width, height: max(0, area.height - questionsBottom))
            : place == .reaction ? reactionSpot : isSideways ? sideSpot : greetingSpot
        let width: CGFloat
        let left: CGFloat
        if below {
            // Under a question the whole picture stays on the card: his outstretched hand reaches to its edges
            width = max(0, min(area.width, spot.height * EngineerArt.aspect))
            left = min(max(0, area.width / 2 - width * EngineerArt.headCentre), area.width - width)
        } else if beside {
            // Beside the column. The curious picture's hand reaches the card's edge; the pointing one has empty canvas
            // on its right, so he stands that much further from what he points at
            let room = max(0, area.width - columnEdge - 2)
            width = min(room, area.height * EngineerArt.aspect, 484)
            left = columnEdge + (room - width) * (isCompact ? 0 : 0.3) + (pose == .pointing ? width * EngineerArt.pointingGap : 0)
        } else {
            let room = isSideways && place == .greeting ? spot.width : area.width
            width = max(0, min(room / EngineerArt.figureShare, spot.height * EngineerArt.aspect))
            // His head in the middle of his room; the empty right of the picture hangs over
            left = spot.midX - width * EngineerArt.headCentre
        }
        let height = width / EngineerArt.aspect
        // Beside a question he points level with what is to be chosen. Greeting or wondering about the name he points at
        // nothing, so he stands mid-height
        let aim = place == .grade ? classesY : wheelY
        let top = !beside ? spot.maxY - height
            : midHeight ? (area.height - height) / 2 : aim - height * EngineerStageView.fingertip
        // An iPhone has him on the first screen only. Under a question he is only shown with room to be worth seeing
        // (very large text leaves none)
        let placed = asSheet && place != .greeting ? false
            : beside ? midHeight || aim > 0 : below ? questionsBottom > 0 && spot.height > 140 : spot.height > 0

        return ZStack(alignment: .topLeading) {
            if placed {
                EngineerStageView(pose: pose, verticalOffset: top)
                    .equatable()
                    .frame(width: width, height: height)
                    .offset(x: left)
                    .id(place)
                    .transition(.opacity)
            }
        }
        .frame(width: area.width, height: area.height, alignment: .topLeading)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: place)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: placed)
        .allowsHitTesting(false)
    }

    // MARK: Screen 1: hello

    private var greetingTitle: some View {
        typedText(Self.title, from: 0)
            .font(.largeTitle.bold())
            .foregroundStyle(AppTheme.typographyYellow)
            .minimumScaleFactor(0.7)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }

    /// iPad: the title across the top, then the introduction and Get Started in the column the questions use, the button
    /// centred in it as Continue is, and their middle level with his
    private func greetingColumn(columnWidth: CGFloat, margin: CGFloat) -> some View {
        VStack(spacing: 0) {
            greetingTitle
                .padding(.horizontal, 24)
                .padding(.top, 20)

            VStack(alignment: .leading, spacing: 14) {
                typedText(Self.introduction, from: Self.title.count, alignment: .leading)
                    .font(.title3)
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                // Its own width, as Continue has, centred in the column
                primaryButton("Get Started", enabled: true) { go(to: 1) }
                    .frame(maxWidth: .infinity)
                    .padding(.top, Self.buttonGap)
            }
            .frame(width: max(columnWidth, 0), alignment: .leading)
            .padding(.leading, margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

            // The title's room again underneath, so the column is centred on the card's middle as he is
            greetingTitle
                .padding(.top, 20)
                .hidden()
                .accessibilityHidden(true)
        }
        .transition(.opacity)
    }

    /// The greeting with him under it (an iPhone, or a narrow iPad window). `sideRoom` is what the words leave free on the
    /// right for him, on an iPhone on its side
    private func greeting(sideRoom: CGFloat) -> some View {
        VStack(spacing: 14) {
            greetingTitle
            typedText(Self.introduction, from: Self.title.count)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(maxWidth: 560)
                .fixedSize(horizontal: false, vertical: true)

            // His place; he is drawn over it, so he can travel from here to the questions
            Color.clear
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { greetingSpot = $0 }

            primaryButton("Get Started", enabled: true) { go(to: 1) }
        }
        .multilineTextAlignment(.center)
        // On an iPhone, Get Started lines up with the Continue buttons of the screens after it
        .padding(.leading, asSheet ? 18 : 24)
        .padding(.trailing, (asSheet ? 18 : 24) + sideRoom)
        .padding(.top, isSideways ? 4 : isCompact ? 24 : 20)
        .padding(.bottom, 8)
        .transition(.opacity)
    }

    /// Only the letters typed so far are drawn, over room kept for the whole string so nothing below moves.
    private func typedText(_ string: String, from start: Int, alignment: TextAlignment = .center) -> some View {
        let count = reduceMotion ? string.count : min(max(typed - start, 0), string.count)
        let edge: Alignment = alignment == .leading ? .topLeading : .top
        return ZStack(alignment: edge) {
            Text(string).hidden()
            Text(string.prefix(count))
        }
        .multilineTextAlignment(alignment)
        .frame(maxWidth: .infinity, alignment: edge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(string)
    }

    private func finishTyping() {
        typed = Self.title.count + Self.introduction.count
    }

    private func typeGreeting() async {
        guard !reduceMotion else { return }
        while typed < Self.title.count + Self.introduction.count {
            try? await Task.sleep(for: .milliseconds(25))
            guard !Task.isCancelled else { return }
            typed += 1
        }
    }

    // MARK: The beat between the grade and the daily time

    private var reactionLine: String { "Great, \(trimmedName)! One last thing…" }

    private var reaction: some View {
        VStack(spacing: 14) {
            Text(reactionLine)
                .font(.title.bold())
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            // His place. Without him (iPhone) the line stands alone in the middle
            if !asSheet {
                Color.clear
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { reactionSpot = $0 }
            }
        }
      .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 16)
        .transition(.opacity)
    }

    private func finishDetails() {
        isNameFieldFocused = false
        guard !reduceMotion else {
            go(to: 3)
            return
        }
        withAnimation(.easeInOut(duration: 0.25)) { isShowingReaction = true }
        AccessibilityNotification.Announcement(reactionLine).post()
        reactionTask = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.3)) {
                isShowingReaction = false
                step = 3
            }
        }
    }

    // MARK: Screens 2 and 3: the questions

    private func questions(columnWidth: CGFloat, margin: CGFloat) -> some View {
        ScrollView {
            Group {
                switch step {
                case 1: nameAndPicture(columnWidth: columnWidth)
                case 2: classQuestion
                default: dailyTime
                }
            }
            .frame(width: max(columnWidth, 0), alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.space)).maxY } action: { questionsBottom = $0 }
            .padding(.leading, asSheet ? 0 : margin)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: asSheet ? .center : .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .defaultScrollAnchor(isStacked ? .top : .center, for: .alignment)
        .transition(.opacity)
    }

    /// iPhone: the question, then its choices in the room under it, and Continue held at the bottom of the sheet
    private func phoneQuestion(columnWidth: CGFloat) -> some View {
        // Continue has its own room under the scrolling choices, so nothing passes behind it when the keyboard is up
        VStack(spacing: 0) {
            GeometryReader { area in
                ScrollViewReader { scroller in
                    ScrollView {
                        Group {
                            switch step {
                            case 1: nameAndPicture(columnWidth: columnWidth)
                            case 2: classQuestion
                            default: dailyTime
                            }
                        }
                        .padding(.vertical, isSideways ? 4 : 12)
                        .frame(width: max(columnWidth, 0), alignment: .leading)
                        // At least the whole room, so the choices can sit in the middle of what the question leaves free
                        .frame(minHeight: area.size.height, alignment: .top)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollDismissesKeyboard(.interactively)
                    // On its side the keyboard leaves only a strip: keep the whole name field in it
                    .onChange(of: area.size.height) {
                        if isSideways && isNameFieldFocused { scroller.scrollTo(Self.nameField, anchor: .center) }
                    }
                }
            }
            // On its side there is no room for it above the keyboard; the keyboard's Done key brings it back
            if !(isSideways && step == 1 && isNameFieldFocused) {
                continueButton
                    .frame(width: max(columnWidth, 0))
                    .padding(.vertical, 8)
            }
        }
        .transition(.opacity)
    }

    /// Moves the question on screen to the next one
    @ViewBuilder
    private var continueButton: some View {
        switch step {
        // Initials, greetings and the profile list all need a name, so Continue waits for one
        case 1: primaryButton("Continue", enabled: !trimmedName.isEmpty) { go(to: 2) }
        case 2: primaryButton("Continue", enabled: selectedGrade != nil, action: finishDetails)
        default:
            primaryButton("Continue", enabled: true) {
                // A class has been chosen by the time this screen shows
                guard let selectedGrade else { return }
                onGetStarted(trimmedName, shownAvatar, monogramSeed, selectedGrade, dailyMinutes)
            }
        }
    }

    private func prompt(_ text: String) -> some View {
        Text(text)
            .font(asSheet ? .title.bold() : .title2.weight(.semibold))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    /// The name and, under it, the picture that goes with it.
    private func nameAndPicture(columnWidth: CGFloat) -> some View {
        // An iPhone on its side is short: closer lines there keep a whole row of pictures above Continue
        let isShort = asSheet && isSideways
        return VStack(alignment: .leading, spacing: isShort ? 8 : 14) {
            prompt("How should I call you?")
            // The system's text field in a glass capsule with its clear button, as the earlier setup had it
            HStack {
                TextField("Your Name", text: $studentName)
                    .scaledFont(size: isCompact ? 18 : 19)
                    .foregroundStyle(.white)
                    .focused($isNameFieldFocused)
                    .textContentType(.givenName)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { isNameFieldFocused = false }
                if !studentName.isEmpty {
                    Button { studentName = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.5))
                    }
                    .accessibilityLabel("Clear name")
                }
            }
            .padding(.horizontal, isCompact ? 20 : 22)
            .frame(minHeight: isCompact ? 52 : 58)
            .litmusGlass(interactive: true, in: Capsule())
            // The whole capsule takes the tap, not only the words in it
            .contentShape(Capsule())
            .onTapGesture { isNameFieldFocused = true }
            .id(Self.nameField)

            // On a phone this is the second, smaller heading under the question
            Text("Choose your profile picture")
                .font(asSheet ? .title3.weight(.semibold) : .title2.weight(.semibold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, isShort ? 0 : asSheet ? 12 : 6)
            pictureGrid(columnWidth: columnWidth)

            if !asSheet {
                continueButton
                    .frame(maxWidth: .infinity)
                    .padding(.top, Self.buttonGap)
            }
        }
    }

    /// Their initials, four characters, Classic pictures and the button that opens them all: two rows of five on an iPad,
    /// three rows of four larger ones on an iPhone, which has the height for them, or two of six on its side.
    private func pictureGrid(columnWidth: CGFloat) -> some View {
        let columns = asSheet ? (isSideways ? 6 : 4) : 5
        let spacing: CGFloat = asSheet ? 14 : 10
        let largest: CGFloat = asSheet ? (isSideways ? 64 : 80) : isCompact ? 62 : 72
        let size = min(largest, max(44, (columnWidth - spacing * CGFloat(columns - 1)) / CGFloat(columns)))
        var shown = [ProfileAvatar.monogram, 0, 4, 7, 11] + classicPicks.prefix(asSheet ? 6 : 4)
        // A pick from the full picker takes the last Classic place
        if !shown.contains(shownAvatar) { shown[shown.count - 1] = shownAvatar }
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: columns), spacing: asSheet ? 16 : 14) {
            ForEach(shown, id: \.self) { choice in
                let selected = shownAvatar == choice
                Button {
                    chosenAvatar = choice
                    isNameFieldFocused = false
                } label: {
                    ProfileAvatar(index: choice, size: size, ring: selected ? AppTheme.accent : .white.opacity(0.18),
                                  name: trimmedName, monogramSeed: monogramSeed)
                        .overlay(alignment: .bottomTrailing) {
                            if selected {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 18))
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, AppTheme.accent)
                            }
                        }
                }
                .buttonStyle(.pressSpring)
                .accessibilityLabel(choice == ProfileAvatar.monogram ? "Initials" : "Picture")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Button {
                isNameFieldFocused = false
                showAllAvatars = true
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: max(0, size - 18), height: max(0, size - 18))
            }
            .litmusGlassButton()
            .buttonBorderShape(.circle)
            .tint(.white)
            .frame(width: size, height: size)
            .accessibilityLabel("More pictures")
        }
        .padding(.horizontal, 2)
    }

    private var classQuestion: some View {
        // An iPhone on its side: closer lines, so all five classes are in view above Continue
        let isShort = asSheet && isSideways
        return VStack(alignment: .leading, spacing: isShort ? 8 : 14) {
            prompt("Which grade are you in?")
            if asSheet {
                note("Content is based on the NCERT curriculum.")
                Spacer(minLength: isShort ? 0 : 8)
                classRows
                Spacer(minLength: isShort ? 0 : 8)
            } else {
                classPills
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.space)).midY } action: { classesY = $0 }
                Text("Content is based on the NCERT curriculum.")
                    .font(.body)
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
                continueButton
                    .frame(maxWidth: .infinity)
                    .padding(.top, Self.buttonGap)
            }
        }
    }

    /// The line under an iPhone's question
    private func note(_ text: String) -> some View {
        Text(text)
            .font(.body)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// iPhone: a row the width of the screen for each class, the chosen one filled and ticked; three to a line on its side
    private var classRows: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: isSideways ? 3 : 1),
                  spacing: isSideways ? 8 : 12) {
            ForEach(6...10, id: \.self) { grade in
                let selected = selectedGrade == grade
                Button {
                    selectedGrade = grade
                } label: {
                    HStack {
                        Text("Class \(grade)")
                            .lineLimit(1)
                            .layoutPriority(1)
                        Spacer(minLength: isSideways ? 4 : 12)
                        Image(systemName: "checkmark")
                            .opacity(selected ? 1 : 0)
                            .accessibilityHidden(true)
                    }
                    .scaledFont(size: 17, weight: .semibold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, isSideways ? 0 : 10)
                    .frame(maxWidth: .infinity, minHeight: isSideways ? 24 : 34)
                }
                .litmusGlassStyle(prominent: selected)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .tint(selected ? AppTheme.accent : .white)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var classPills: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 82), spacing: 10)], spacing: 10) {
            ForEach(6...10, id: \.self) { grade in
                let selected = selectedGrade == grade
                Button {
                    selectedGrade = grade
                } label: {
                    Text("Class \(grade)")
                        .scaledFont(size: 16)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 32)
                }
                .litmusGlassStyle(prominent: selected)
                .buttonBorderShape(.capsule)
                .tint(selected ? AppTheme.accent : .white)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var dailyTime: some View {
        // An iPhone on its side: closer lines and a shorter wheel, so all of it is above Continue
        let isShort = asSheet && isSideways
        return VStack(alignment: .leading, spacing: isShort ? 4 : 12) {
            prompt("How much time do you want to study every day?")
            if asSheet {
                note("You can change this later in Settings.")
                Spacer(minLength: isShort ? 0 : 8)
            }
            Picker("Daily Study Time", selection: $dailyMinutes) {
                ForEach(DailyGoalChoices.minutes, id: \.self) { minutes in
                    Text(DailyGoalChoices.label(minutes)).tag(minutes)
                }
            }
            .pickerStyle(.wheel)
            // The system's full wheel where a phone is upright and has the height for it
            .frame(height: isShort ? 110 : asSheet ? 216 : 130)
            .clipped()
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.space)).midY } action: { wheelY = $0 }

            if asSheet {
                Spacer(minLength: isShort ? 0 : 8)
            } else {
                continueButton
                    .frame(maxWidth: .infinity)
                    .padding(.top, Self.buttonGap)
            }
        }
    }

    /// The same blue capsule as the setup screens' buttons.
    private func primaryButton(_ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .scaledFont(size: 17, weight: .semibold)
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, isCompact && !isStacked && !asSheet && step > 0 ? 12 : 36)
                .padding(.vertical, 4)
                // The width of the sheet on an iPhone, its own words' width on an iPad
                .frame(maxWidth: asSheet ? .infinity : nil)
        }
        .litmusProminentGlassButton()
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .tint(AppTheme.accent)
        .disabled(!enabled)
    }

    // MARK: - Moving

    private func go(to target: Int) {
        let next = min(max(target, 0), Self.stepCount - 1)
        guard next != step else { return }
        isNameFieldFocused = false
        finishTyping()
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.4)) { step = next }
    }
}

extension EnvironmentValues {
    /// True while the launch animation still covers the screen
    @Entry var launchSplashVisible = false
}

// MARK: - The engineer

/// The character alone, standing still. Equatable on the only two things that may change him, so nothing typed,
/// tapped or scrolled redraws him.
private struct EngineerStageView: View, Equatable {
    let pose: WelcomeView.EngineerPose
    let verticalOffset: CGFloat

    /// How far down the picture his fingertip is when he points
    static let fingertip: CGFloat = 345.0 / 860.0

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.appReduceMotion) private var appReduceMotion

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.pose == rhs.pose && lhs.verticalOffset == rhs.verticalOffset
    }

    var body: some View {
        ZStack {
            artwork
                // Every picture fills the height from the left, so he is the same size and place in all four
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .id(pose)
                .transition(.opacity)
        }
        .animation(systemReduceMotion || appReduceMotion ? nil : .easeInOut(duration: 0.28), value: pose)
        // The cut at the waist melts into the card
        .mask(LinearGradient(stops: [.init(color: .black, location: 0.8), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
        .offset(y: verticalOffset)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var artwork: some View {
        switch pose {
        case .waving: sheetPose(EngineerArt.waving)
        case .pointing: sheetPose(EngineerArt.pointing)
        case .curious: Image("engineer_curious").resizable().scaledToFit()
        case .foldedArms: Image("engineer_folded_arms").resizable().scaledToFit()
        }
    }

    @ViewBuilder private func sheetPose(_ image: UIImage?) -> some View {
        if let image {
            Image(uiImage: image).resizable().scaledToFit()
        } else {
            Image(systemName: "figure.wave")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.white.opacity(0.4))
                .padding(40)
        }
    }
}

// MARK: - Artwork

/// Waving and pointing are cut from `engineer_poses.png` (left and right halves), from the waist up. The curious and
/// folded-arms assets are drawn to the same scale with his head in the same place, on a wider 1080 x 860 canvas that
/// leaves room for the outstretched hand and question mark.
private enum EngineerArt {
    /// Measured on the 2720 x 1530 original. Both cuts are the same size with him in the same place.
    private static let sheet = CGSize(width: 2720, height: 1530)
    private static let figure = CGSize(width: 848, height: 1508)
    private static let waist: CGFloat = 860
    private static let wavingCut = CGRect(x: 374, y: 14, width: figure.width, height: waist)
    private static let pointingCut = CGRect(x: 1458, y: 14, width: figure.width, height: waist)

    private static let canvasWidth: CGFloat = 1080
    static let aspect = canvasWidth / waist
    /// How much of the canvas's width the waving and pointing cuts take
    static let figureShare = figure.width / canvasWidth
    /// How far across the canvas the middle of his head is
    static let headCentre = 490 / canvasWidth
    /// The share of the picture's width left between a question and his fingertip
    static let pointingGap: CGFloat = 0.08

    private static let composite: CGImage? = {
        if let image = UIImage(named: "engineer_poses") { return image.cgImage }
        guard let path = Bundle.main.path(forResource: "engineer_poses", ofType: "png") else { return nil }
        return UIImage(contentsOfFile: path)?.cgImage
    }()

    static let waving = slice(wavingCut)
    static let pointing = slice(pointingCut)

    private static func slice(_ rect: CGRect) -> UIImage? {
        guard let composite else { return nil }
        let scale = CGAffineTransform(scaleX: CGFloat(composite.width) / sheet.width,
                                      y: CGFloat(composite.height) / sheet.height)
        return composite.cropping(to: rect.applying(scale)).map { UIImage(cgImage: $0) }
    }
}

// MARK: - Previews

#Preview("iPad Landscape", traits: .landscapeLeft) {
    WelcomeView()
}

#Preview("iPhone Portrait", traits: .portrait) {
    WelcomeView()
}


/// The daily goals a learner can pick, the same list in setup and in Settings: 5 to 120 minutes in steps of 5
enum DailyGoalChoices {
    static let minutes = Array(stride(from: 5, through: 120, by: 5))

    /// "30 min"; a longer goal set before these choices existed reads in hours
    static func label(_ minutes: Int) -> String {
        guard minutes > 120 else { return "\(minutes) min" }
        let hours = minutes / 60, rest = minutes % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }

    /// The choices, with the goal already set added if it is not one of them, so the wheel can show it
    static func choices(including current: Int) -> [Int] {
        minutes.contains(current) ? minutes : (minutes + [current]).sorted()
    }
}
