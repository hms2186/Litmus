import SwiftUI
import UIKit

/// Setting up a learner, at first launch and from Add Profile: the race engineer introduces himself a letter at a time, then moves
/// aside: he wonders about the name, points at the class on the same card, folds his arms for a beat, then points at
/// the daily study time. Nothing moves while the student is typing or choosing; only his pose crossfades.
/// Whoever presents it saves the answers: `MainTabView` the first time, the profile picker for another learner.
struct WelcomeView: View {
    /// The answers, when the last "Continue" is pressed. The name is empty if none was given.
    var onGetStarted: (_ name: String, _ grade: Int, _ dailyMinutes: Int) -> Void = { _, _, _ in }
    /// The progress kept in iCloud was restored instead, so there is nothing to set up.
    var onRestored: () -> Void = {}
    /// Set when another learner is being added: Back on the first screen leaves, and iCloud is not offered.
    var onCancel: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.appReduceMotion) private var appReduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.launchSplashVisible) private var splashVisible
    /// A learner reinstalling Litmus is offered the progress kept in their iCloud before setup begins
    @ObservedObject private var cloudBackup = CloudBackup.shared

    @State private var step = 0
    @State private var studentName = ""
    @State private var hasSubmittedName = false
    @State private var selectedGrade: Int? = nil
    @State private var dailyMinutes: Int = 30
    /// Which of the two questions on the name and grade card is in hand
    @State private var activeInputTarget: InputTarget = .name
    /// The short "Great!" between the grade and the daily time
    @State private var isShowingReaction = false
    @State private var reactionTask: Task<Void, Never>?
    @State private var reactionSpot: CGRect = .zero
    @FocusState private var isNameFieldFocused: Bool

    private enum InputTarget {
        case name, grade
    }

    /// Letters of the greeting shown so far, counted across the title and then the introduction
    @State private var typed = 0
    /// Measured on the card: the room kept for him when he stands centre stage, and the height of what he points at
    @State private var greetingSpot: CGRect = .zero
    @State private var classesY: CGFloat = 0
    @State private var wheelY: CGFloat = 0

    private static let stepCount = 3
    private static let title = "Welcome to Litmus"
    private static let introduction = "I’m your race engineer. We’ll break chapters into focused study stints and test what you can explain out loud."
    private static let space = "stage"

    private var reduceMotion: Bool { systemReduceMotion || appReduceMotion }
    private var isCompact: Bool { sizeClass == .compact }
    private var trimmedName: String { studentName.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        GeometryReader { geo in
            // The same card as the setup screens: its size, fill, hairline and shadow
            let width = max(0, min(960, geo.size.width - (isCompact ? 32 : 48)))
            let height = max(0, min(isCompact ? 780 : 620, geo.size.height - (isCompact ? 16 : 48)))
            let shape = RoundedRectangle(cornerRadius: 32, style: .continuous)
            ZStack {
                shape
                    .fill(Color(red: 22/255, green: 22/255, blue: 25/255).opacity(0.96))
                    .overlay(shape.stroke(Color.white.opacity(0.12), lineWidth: 1))
                    .shadow(color: .black.opacity(0.60), radius: 30, y: 12)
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
        // The keyboard slides over the card instead of squashing it, so nothing jumps while typing
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .background {
            ZStack {
                Color(red: 14/255, green: 14/255, blue: 16/255)
                SplashBackdrop()
            }
            .ignoresSafeArea()
        }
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
        // Back in the name box, he wonders about the name again, even with the classes showing
        .onChange(of: isNameFieldFocused) { _, focused in
            if focused { activeInputTarget = .name }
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
        let columnWidth = isCompact ? max(cardWidth * 0.54, 0)
            : isUpright ? max(290, cardWidth * 0.4)
            : min(460, cardWidth * 0.56)
        let margin: CGFloat = isCompact ? 18 : isUpright ? 28 : 40
        return GeometryReader { area in
            ZStack(alignment: .topLeading) {
                Group {
                    if isShowingReaction {
                        reaction
                    } else if step == 0 {
                        greeting
                    } else {
                        questions(columnWidth: columnWidth, margin: margin)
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
        case greeting, details, reaction, dailyTime
    }

    private var placement: Placement {
        if isShowingReaction { return .reaction }
        return switch step {
        case 0: .greeting
        case 1: .details
        default: .dailyTime
        }
    }

    private var pose: EngineerPose {
        switch placement {
        case .greeting: .waving
        case .details: activeInputTarget == .name ? .curious : .pointing
        case .reaction: .foldedArms
        case .dailyTime: .pointing
        }
    }

    private func engineer(in area: CGSize, columnEdge: CGFloat) -> some View {
        let place = placement
        let beside = place == .details || place == .dailyTime
        let spot = place == .reaction ? reactionSpot : greetingSpot
        let width: CGFloat
        let left: CGFloat
        if beside {
            // Beside the column, his fingertip just past its edge
            let room = max(0, area.width - columnEdge - 2)
            width = min(room, area.height * EngineerArt.aspect, 484)
            left = columnEdge + (room - width) * (isCompact ? 0 : 0.3)
        } else {
            width = max(0, min(area.width / EngineerArt.figureShare, spot.height * EngineerArt.aspect))
            // His head in the middle; the empty right of the picture hangs over
            left = area.width / 2 - width * EngineerArt.headCentre
        }
        let height = width / EngineerArt.aspect
        // Curious or pointing, he keeps the one place level with the classes, so the change of pose moves nothing
        let aim = place == .details ? classesY : wheelY
        let top = beside ? aim - height * EngineerStageView.fingertip : spot.maxY - height
        let placed = beside ? aim > 0 : spot.height > 0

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

    private var greeting: some View {
        VStack(spacing: 14) {
            typedText(Self.title, from: 0)
                .font(.largeTitle.bold())
                .foregroundStyle(AppTheme.typographyYellow)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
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
        .padding(.horizontal, 24)
        .padding(.top, isCompact ? 24 : 20)
        .padding(.bottom, 8)
        .transition(.opacity)
    }

    /// Only the letters typed so far are drawn, centred, over room kept for the whole string so nothing below moves.
private func typedText(_ string: String, from start: Int) -> some View {
        let count = reduceMotion ? string.count : min(max(typed - start, 0), string.count)
        return ZStack(alignment: .top) {
            Text(string).hidden()
            Text(string.prefix(count))
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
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

    private var reactionLine: String {
        trimmedName.isEmpty ? "Great! One last thing…" : "Great, \(trimmedName)! One last thing…"
    }

    private var reaction: some View {
        VStack(spacing: 14) {
            Text(reactionLine)
                .font(.title.bold())
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Color.clear
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { reactionSpot = $0 }
        }
      .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 16)
        .transition(.opacity)
    }

    private func finishDetails() {
        isNameFieldFocused = false
        guard !reduceMotion else {
            go(to: 2)
            return
        }
        withAnimation(.easeInOut(duration: 0.25)) { isShowingReaction = true }
        AccessibilityNotification.Announcement(reactionLine).post()
        reactionTask = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.3)) {
                isShowingReaction = false
                step = 2
            }
        }
    }

    // MARK: Screens 2 and 3: the questions

    private func questions(columnWidth: CGFloat, margin: CGFloat) -> some View {
        ScrollView {
            Group {
                if step == 1 {
                    nameThenClass
                } else {
                    dailyTime
                }
            }
            .frame(width: max(columnWidth, 0), alignment: .leading)
            .padding(.leading, margin)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .defaultScrollAnchor(.center, for: .alignment)
        .transition(.opacity)
    }

    private func prompt(_ text: String) -> some View {
        Text(text)
            .font(.title2.weight(.semibold))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    /// The class question appears once the name is submitted (or left blank), directly beneath it. Its room is held from the start,
    /// so revealing it shifts neither the name box nor the engineer.
    private var nameThenClass: some View {
        VStack(alignment: .leading, spacing: 14) {
            prompt("How should I call you?")
            TextField("First name or nickname", text: $studentName)
                .focused($isNameFieldFocused)
                .textContentType(.givenName)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(hasSubmittedName ? .done : .next)
                .onSubmit(submitName)
                .padding(.horizontal, 14)
                .frame(minHeight: 50)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .contentShape(Rectangle())
                .onTapGesture { isNameFieldFocused = true }

            ZStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 14) {
                    prompt("Which grade are you in?")
                        .padding(.top, 6)
                    classPills
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.space)).midY } action: { classesY = $0 }
                    Text("Content is based on the NCERT curriculum.")
                        .font(.body)
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                    primaryButton("Continue", enabled: selectedGrade != nil, action: finishDetails)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 6)
                }
                .opacity(hasSubmittedName ? 1 : 0)
                .allowsHitTesting(hasSubmittedName)
                .accessibilityHidden(!hasSubmittedName)

                if !hasSubmittedName {
                    primaryButton("Next", enabled: true, action: submitName)
                        .frame(maxWidth: .infinity)
                        .transition(.opacity)
                }
            }
        }
    }

    private var classPills: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 82), spacing: 10)], spacing: 10) {
            ForEach(6...10, id: \.self) { grade in
                let selected = selectedGrade == grade
                Button {
                    selectedGrade = grade
                    isNameFieldFocused = false
                    activeInputTarget = .grade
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

    /// The name is optional: there is no way to skip, so a blank one must not hold anyone here.
    private func submitName() {
        isNameFieldFocused = false
        activeInputTarget = .grade
        guard !hasSubmittedName else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) { hasSubmittedName = true }
    }

    private var dailyTime: some View {
        VStack(alignment: .leading, spacing: 12) {
            prompt("How much time do you want to study every day?")
            Picker("Daily Study Time", selection: $dailyMinutes) {
                ForEach(Array(stride(from: 5, through: 120, by: 5)), id: \.self) { minutes in
                    Text("\(minutes) min").tag(minutes)
                }
            }
            .pickerStyle(.wheel)
            .frame(height: 130)
            .clipped()
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.space)).midY } action: { wheelY = $0 }

            primaryButton("Continue", enabled: true) {
                // A class has been chosen by the time this screen shows
                guard let selectedGrade else { return }
                onGetStarted(trimmedName, selectedGrade, dailyMinutes)
            }
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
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
                .padding(.horizontal, isCompact && step > 0 ? 12 : 36)
                .padding(.vertical, 4)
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
