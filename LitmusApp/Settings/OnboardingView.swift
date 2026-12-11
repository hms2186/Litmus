//
//  OnboardingView.swift
//  Prototype
//
//  Official Apple HIG Sheet Implementation of Figma Nodes:
//  - 995:1118: "Welcome" Screen (Welcome + Litmus : Focus ,Explain, Revise + Get Started!)
//  - 626:3250: "Super License" Screen 1 (Tell me about yourself - What Should I Call You? & Academic Year Grade)
//  - 987:1477: "Super License" Screen 2 (A bit more about your Education - curriculum)
//  Strictly adheres to Apple HIG Sheets, SF Pro Typography, and interactive navigation.
//

import SwiftUI
import UIKit

public struct OnboardingView: View {
    @Environment(\.dismiss) private var dismiss
    
    public enum OnboardingStep: Int, CaseIterable {
        case welcome = 0    // Node 995:1118
        case name = 1       // Node 626:3250
        case education = 2  // Node 987:1477
        case goal = 3       // Daily study goal
    }
    
    // Initial bindings / callbacks
    public var initialName: String
    public var initialAcademicYear: String
    public var initialNationality: String
    public var onSave: (String, String, String, String) -> Void
    public var onDismiss: (() -> Void)?
    /// The picture chosen on the name step, reported just before `onSave`.
    public var onAvatarChosen: (Int) -> Void
    /// The monogram colour chosen on the name step, reported just before `onSave`, so it belongs to this learner.
    public var onMonogramSeedChosen: (Int) -> Void
    /// Adding another profile (the + in the profile picker): a back chevron steps back, and leaves from the first step.
    /// The first-time onboarding has no chevron.
    public var showsBackChevron: Bool
    /// Shown in the system's own sheet (iPhone): the sheet supplies the rounded card, the grabber and the dimming, so no
    /// card of our own is drawn inside it.
    public var asSheet: Bool
    
    // State properties for interactive flow
    @State private var currentStep: OnboardingStep = .welcome
    /// Top edge of the on-screen keyboard in screen coordinates (nil while it is hidden)
    @State private var keyboardTop: CGFloat?
    @State private var cardFrame: CGRect = .zero
    /// A learner reinstalling Litmus is offered the progress kept in their iCloud before setup begins.
    @ObservedObject private var cloudBackup = CloudBackup.shared
    /// Compact width (iPhone, or a narrow iPad window): each step stacks its picture above its content.
    /// Regular width keeps the iPad layout exactly as designed.
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.appReduceMotion) private var reduceMotion
    @Environment(\.litmusScale) private var litmusScale
    private var isCompact: Bool { sizeClass == .compact }
    @State private var name: String
    @State private var academicYear: String
    @State private var curriculum: String
    @State private var avatar: Int
    @State private var showAllAvatars = false
    /// Four classic pictures drawn at random each time onboarding opens (chosen once per screen, so they do not change while it is open)
    @State private var classicPicks: [Int] = Array(ProfileAvatar.classicChoices.shuffled().prefix(4))
    /// Minutes the learner wants to study each day, chosen on the wheel
    @State private var dailyGoalMinutes = 120
    /// A new monogram colour each time this screen appears.
    @State private var monogramSeed = Int.random(in: 0..<1000)
    
    // Available choices matching Figma & adolescent learning curriculum (Grade 9 and 10)
    private let availableGrades: [String] = [
        "Grade 9", "Grade 10"
    ]
    
    private let availableCurriculums: [String] = ["NCERT", "ICSE", "NGSS", "International Baccalaureate"]
    
    public init(
        initialName: String = "Aarushi",
        initialAcademicYear: String = "Grade 10",
        initialNationality: String = "India",
        onSave: @escaping (String, String, String, String) -> Void,
        onDismiss: (() -> Void)? = nil,
        onAvatarChosen: @escaping (Int) -> Void = { _ in },
        onMonogramSeedChosen: @escaping (Int) -> Void = { _ in },
        showsBackChevron: Bool = false,
        asSheet: Bool = false
    ) {
        self.asSheet = asSheet
        self.onAvatarChosen = onAvatarChosen
        self.onMonogramSeedChosen = onMonogramSeedChosen
        // A new profile starts on one of the characters; the first-time setup starts on the saved picture
        self.initialName = initialName
        self.initialAcademicYear = initialAcademicYear
        self.initialNationality = initialNationality
        self.onSave = onSave
        self.onDismiss = onDismiss
        self.showsBackChevron = showsBackChevron
        
        self._name = State(initialValue: initialName)
        // Nothing is chosen until the learner chooses it
        self._academicYear = State(initialValue: "")
        self._curriculum = State(initialValue: "")
        self._avatar = State(initialValue: ProfileAvatar.monogram)
        
        self._currentStep = State(initialValue: .welcome)
    }
    
    private var restoreOffer: Binding<Bool> {
        Binding(get: { !showsBackChevron && currentStep == .welcome && cloudBackup.offer != nil }, set: { _ in })
    }

    public var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let cardWidth: CGFloat = asSheet ? geo.size.width : max(0, min(960, geo.size.width - 48))
                // iPad keeps the 620-point design height; a phone's narrow card may use more of its tall screen
                let cardHeight: CGFloat = asSheet ? geo.size.height : max(0, min(isCompact ? 780 : 620, geo.size.height - 48))
                
                // The card keeps its size under the keyboard (see below), so it is moved up just enough to keep its bottom,
                // and the Next button on it, clear of the keyboard. Only iPad needs this: a phone resizes the card instead.
                // Its position is measured (cardFrame), not worked out, so it is right at every iPad size. The lift never goes
                // so far that the card's top leaves the screen: where the keyboard is too tall for both (landscape), the
                // Return key moves on instead.
                let keyboardLift: CGFloat = (isCompact || asSheet || cardFrame == .zero) ? 0
                    : min(max(0, cardFrame.maxY - (keyboardTop ?? .infinity) + 16), max(0, cardFrame.minY - 24)) / max(litmusScale, 0.01)
                ZStack {
                    // Where the card really sits on screen, measured without the lift applied to it
                    Color.clear
                        .frame(width: cardWidth, height: cardHeight)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { cardFrame = $0 }
                        .allowsHitTesting(false)
                    // Liquid Glass card over the launch backdrop
                    ZStack(alignment: .topLeading) {
                        if !asSheet {
                            RoundedRectangle(cornerRadius: 32, style: .continuous)
                                .fill(Color(red: 22/255, green: 22/255, blue: 25/255).opacity(0.96))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 32, style: .continuous)
                                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                                )
                                .shadow(color: Color.black.opacity(0.60), radius: 30, y: 12)
                        }
                        
                        // Card Content
                        VStack(spacing: 0) {
                            switch currentStep {
                            case .welcome:
                                welcomeStepView(cardWidth: cardWidth, cardHeight: cardHeight)
                                    .transition(reduceMotion ? .opacity : .asymmetric(
                                        insertion: .opacity.combined(with: .scale(scale: 0.98)),
                                        removal: .opacity.combined(with: .offset(x: -40))
                                    ))
                            case .name:
                                nameStepView(cardWidth: cardWidth, cardHeight: cardHeight)
                                    .transition(reduceMotion ? .opacity : .asymmetric(
                                        insertion: .opacity.combined(with: .offset(x: 40)),
                                        removal: .opacity.combined(with: .offset(x: -40))
                                    ))
                            case .education:
                                educationStepView(cardWidth: cardWidth, cardHeight: cardHeight)
                                    .transition(reduceMotion ? .opacity : .asymmetric(
                                        insertion: .opacity.combined(with: .offset(x: 40)),
                                        removal: .opacity.combined(with: .offset(x: -40))
                                    ))
                            case .goal:
                                goalStepView(cardWidth: cardWidth, cardHeight: cardHeight)
                                    .transition(reduceMotion ? .opacity : .asymmetric(
                                        insertion: .opacity.combined(with: .offset(x: 40)),
                                        removal: .opacity.combined(with: .scale(scale: 0.98))
                                    ))
                            }
                        }
                        .frame(width: cardWidth, height: cardHeight)
                        .clipped()
                        // Next sits at the centre of the sheet, at the same height on both steps
                        .overlay(alignment: .bottom) {
                            if currentStep == .name {
                                onboardingButton("Next", enabled: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                                    withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.35)) { currentStep = .education }
                                }
                                .padding(.bottom, isCompact ? 12 : 44)
                                .transition(.opacity)
                            } else if currentStep == .education {
                                onboardingButton("Next", enabled: !curriculum.isEmpty && !academicYear.isEmpty) {
                                    withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.35)) { currentStep = .goal }
                                }
                                .padding(.bottom, isCompact ? 12 : 44)
                                .transition(.opacity)
                            } else if currentStep == .goal {
                                onboardingButton("Let’s Begin!", enabled: true) { finish() }
                                .padding(.bottom, isCompact ? 12 : 44)
                                .transition(.opacity)
                            }
                        }

                        // Back sits on the sheet itself, top leading
                        if showsBackChevron || currentStep != .welcome {
                            Button(action: goBack) {
                                Image(systemName: "chevron.backward")
                                    .font(.system(size: 17, weight: .semibold))
                                    .frame(width: 28, height: 28)
                            }
                            .litmusGlassButton()
                            .buttonBorderShape(.circle)
                            .tint(.white)
                            .padding(.leading, backChevronLeading)
                            .padding(.top, 24)
                            .accessibilityLabel("Back")
                            .transition(.opacity)
                        }

                        // How much of setup is left, quietly at the top: an unfinished task pulls people to finish it
                        if currentStep != .welcome {
                            progressIndicator
                                .frame(width: cardWidth)
                                .padding(.top, 30)
                                .transition(.opacity)
                        }
                    }
                    .frame(width: cardWidth, height: cardHeight)
                    .offset(y: -keyboardLift)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: keyboardLift)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
                guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
                keyboardTop = frame.minY < UIScreen.main.bounds.height ? frame.minY : nil
            }
            // On iPad the card keeps its size under the keyboard: the name field is above it, and squeezing the card into
            // the space left pushed the heading off screen and Next onto the pictures. A phone still makes room
            .ignoresSafeArea(isCompact ? [] : .keyboard)
            .background {
                // Full-bleed, including the bottom safe area, so no grey strip shows under the sheet
                ZStack {
                    if !asSheet {
                        Color(red: 14/255, green: 14/255, blue: 16/255)
                        SplashBackdrop()
                    }
                }
                .ignoresSafeArea()
            }
            .haptic(.impact(weight: .medium), trigger: currentStep)
            // The system's back button: on every step after the first, and on the first when it was opened from Settings
            .navigationBarTitleDisplayMode(.inline)
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
        // The sheet carries the app's own red backdrop, not flat black
        // HIG: a sheet keeps the system's own background and material, so it reads as a layer above the app

        // As a sheet it opens full height with the system grabber; the first-time setup cannot be swiped away half done
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .interactiveDismissDisabled(asSheet && !showsBackChevron)
        // Long enough for any first and last name, short enough to fit the greeting and the radio card
        .onChange(of: name) { _, new in if new.count > 30 { name = String(new.prefix(30)) } }
        // Reinstalling: the progress in the learner's iCloud comes back before setup begins
        .alert("Welcome back", isPresented: restoreOffer) {
            Button("Restore") {
                if CloudBackup.shared.restore() {
                    onDismiss?()
                    dismiss()
                }
            }
            Button("Start Fresh", role: .cancel) {}
        } message: {
            Text("Litmus found progress saved in your iCloud. Restore it?")
        }
        // Presented from the screen itself, not from a picture in the grid inside the sliding card, so it opens at once
        .sheet(isPresented: $showAllAvatars) {
            AvatarPicker(selection: $avatar, name: name, monogramSeed: monogramSeed)
        }
    }
    
    private func goBack() {
        if currentStep == .welcome {
            onDismiss?()
            dismiss()
        } else {
            withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.35)) {
                switch currentStep {
                case .goal: currentStep = .education
                case .education: currentStep = .name
                default: currentStep = .welcome
                }
            }
        }
    }

    // MARK: - Step 1: Welcome Screen (Figma Node 995:1118)
    @ViewBuilder
    private func welcomeStepView(cardWidth: CGFloat, cardHeight: CGFloat) -> some View {
        if isCompact { compactWelcome(cardHeight: cardHeight) } else { regularWelcome(cardWidth: cardWidth, cardHeight: cardHeight) }
    }

    private func regularWelcome(cardWidth: CGFloat, cardHeight: CGFloat) -> some View {
        let formWidth = min(460, cardWidth * 0.50)
        return HStack(spacing: 0) {
            // Left Content Centered (matching Figma Node 995:1118)
            VStack(alignment: .center, spacing: 14) {
                Spacer()
                
                VStack(alignment: .center, spacing: 14) {
                    Text("Welcome")
                        .scaledFont(size: 58, weight: .bold, design: .default)
                        .foregroundStyle(AppTheme.typographyYellow)
                        .lineLimit(1)
                    
                    Text("Litmus: Focus, Explain, Revise")
                        .scaledFont(size: 22, weight: .semibold, design: .default)
                        .foregroundStyle(Color.white)
                        .minimumScaleFactor(0.80)
                        .lineLimit(1)
                }
                
                Spacer().frame(height: 38)
                
                Button {
                    withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.35)) {
                        currentStep = .name
                    }
                } label: {
                    Text("Get Started")
                        .scaledFont(size: 17, weight: .semibold)
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 36)
                        .padding(.vertical, 4)
                }
                .litmusProminentGlassButton()
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .tint(AppTheme.accent)
                
                Spacer()
            }
            .frame(width: formWidth)
            .frame(maxHeight: .infinity, alignment: .center)
            .padding(.leading, 32)
            
            Spacer()
            
            // Right Illustration: Sitting Driver (Figma 995:1118)
            ZStack(alignment: .bottomTrailing) {
                Image("racer_welcome_waving")
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: min(480, cardHeight * 0.90))
                    .padding(.trailing, 28)
                    .padding(.bottom, 20)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
    }
    
    // MARK: - Step 2: Name and picture (Figma "Tell me about yourself")
    @ViewBuilder
    private func nameStepView(cardWidth: CGFloat, cardHeight: CGFloat) -> some View {
        if isCompact { compactName(cardWidth: cardWidth) } else { regularName(cardWidth: cardWidth, cardHeight: cardHeight) }
    }

    /// The Return key does what Next does, once there is a name.
    private func advanceFromName() {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.35)) { currentStep = .education }
    }

    private func regularName(cardWidth: CGFloat, cardHeight: CGFloat) -> some View {
        let formWidth = min(520, cardWidth * 0.55)
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 0)
                (Text("What should I call ").foregroundStyle(.white) + Text("you").foregroundStyle(onboardingYellow) + Text("?").foregroundStyle(.white))
                    .scaledFont(size: 38, weight: .regular)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.bottom, 18)

                HStack {
                    TextField("Your Name", text: $name)
                        .scaledFont(size: 19)
                        .foregroundStyle(.white)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.next)
                        .onSubmit { advanceFromName() }
                    if !name.isEmpty {
                        Button { name = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.5))
                        }
                        .accessibilityLabel("Clear name")
                    }
                }
                .padding(.horizontal, 22)
                .frame(height: 58)
                .frame(width: max(0, formWidth - 40))
                .litmusGlass(interactive: true, in: Capsule())

                (Text("Choose your ").foregroundStyle(.white) + Text("profile picture").foregroundStyle(onboardingYellow))
                    .scaledFont(size: 38, weight: .regular)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.top, 34)
                    .padding(.bottom, 14)

                avatarOptions
                    .frame(width: max(0, formWidth - 40))
                Spacer(minLength: 24)
                Color.clear.frame(height: 70)
                    }
            .padding(.leading, 56)
            .frame(width: formWidth + 56, alignment: .leading)

            Spacer()

            Image("racer_license_thinking")
                .resizable()
                .scaledToFit()
                .frame(maxHeight: min(500, cardHeight * 0.78))
                .padding(.trailing, 24)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 24)
                .accessibilityHidden(true)
        }
    }

    /// Two rows of pictures; "More" opens the full picker used in Settings.
    private var avatarOptions: some View { avatarGrid(columnCount: 5, size: 78) }

    /// The pictures to choose from, in `columnCount` columns of `size`-point pictures (7 × 52 on iPad, 6 × 44 on iPhone).
    private func avatarGrid(columnCount: Int, size: CGFloat) -> some View {
        // Five to a row, in large circles. Row 1: initials, two boy characters and two girl characters. Row 2: four classic pictures
        // and the More button; the classic ones are random each time. A pick from the full picker takes the last classic slot.
        var shown = [ProfileAvatar.monogram, 0, 4, 7, 11] + classicPicks
        if !shown.contains(avatar) { shown[shown.count - 1] = avatar }
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: columnCount)
        return LazyVGrid(columns: columns, spacing: 18) {
            ForEach(shown, id: \.self) { choice in
                Button {
                    withAnimation(.smooth(duration: 0.25)) { avatar = choice }
                } label: {
                    ProfileAvatar(index: choice, size: size, ring: avatar == choice ? AppTheme.accent : Color.white.opacity(0.18), name: name, monogramSeed: monogramSeed)
                        .overlay(alignment: .bottomTrailing) {
                            if avatar == choice {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 18))
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, AppTheme.accent)
                            }
                        }
                }
                .buttonStyle(.pressSpring)
                .accessibilityLabel(choice == ProfileAvatar.monogram ? "Initials" : "Picture")
                .accessibilityAddTraits(avatar == choice ? .isSelected : [])
            }
            Button { showAllAvatars = true } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: size - 18, height: size - 18)
            }
            // The system glass button style handles touch itself; interactive glass inside a custom style
            // swallowed taps on iPadOS 26.6.2
            .litmusGlassButton()
            .buttonBorderShape(.circle)
            .frame(width: size, height: size)
            .accessibilityLabel("More pictures")
        }
        .padding(4)
    }

    // MARK: - Step 3: Curriculum and grade (Figma "A bit more about your Education")
    @ViewBuilder
    private func educationStepView(cardWidth: CGFloat, cardHeight: CGFloat) -> some View {
        if isCompact { compactEducation(cardWidth: cardWidth) } else { regularEducation(cardWidth: cardWidth, cardHeight: cardHeight) }
    }

    private func regularEducation(cardWidth: CGFloat, cardHeight: CGFloat) -> some View {
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                (Text("A bit more about your ").foregroundStyle(.white) + Text("Education").foregroundStyle(onboardingYellow))
                    .scaledFont(size: 36, weight: .regular)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 88)
                    .padding(.bottom, 24)

                Text("Which curriculum do you follow?")
                    .scaledFont(size: 19).foregroundStyle(.white)
                    .padding(.bottom, 14)
                HStack(spacing: 12) {
                    ForEach(availableCurriculums, id: \.self) { item in
                        // Only NCERT has content: the others show, see-through and labelled, but cannot be chosen
                        let offered = item == "NCERT"
                        chip(item == "International Baccalaureate" ? "International\nBaccalaureate" : item, selected: curriculum == item, width: item == "International Baccalaureate" ? 170 : (item == "NCERT" ? 122 : 100)) {
                            if offered { curriculum = item }
                        }
                        .opacity(offered ? 1 : 0.45)
                        .disabled(!offered)
                        .overlay(alignment: .top) {
                            if !offered { comingSoonTag.offset(y: -10) }
                        }
                        .accessibilityLabel(offered ? item : "\(item), coming soon")
                    }
                }
                .padding(.top, 10)          // room for the tags that sit on the chips' top edge
                .padding(.bottom, 16)

                Text("Which grade are you in?")
                    .scaledFont(size: 19).foregroundStyle(.white)
                    .padding(.bottom, 14)
                HStack(spacing: 12) {
                    ForEach(9...10, id: \.self) { grade in
                        chip(ordinal(grade), selected: academicYear == "Grade \(grade)", width: 86) {
                            academicYear = "Grade \(grade)"
                        }
                    }
                }
                .padding(.bottom, 12)

                Spacer(minLength: 24)
            }
            .padding(.leading, 56)
            .frame(maxWidth: 640, alignment: .leading)

            Spacer()

            Image("racer_license_tablet")
                .resizable()
                .scaledToFit()
                .frame(maxHeight: min(380, cardHeight * 0.6))
                .padding(.trailing, 24)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 24)
                .accessibilityHidden(true)
        }
    }

    /// Before iOS 26 the bordered circle is larger than the glass one and starts about 5 points further in; this brings its
    /// edge back to the content's left margin, as on iOS 26.
    private var backChevronLeading: CGFloat {
        if #available(iOS 26.0, *) { return 24 }
        return 19
    }

    // MARK: - Progress (Zeigarnik effect) and Step: daily study time

    /// Steps reached out of three (name, education, daily goal); the first already counts, so the bar never starts empty.
    private var stepsDone: Int {
        switch currentStep {
        case .welcome: return 0
        case .name: return 1
        case .education: return 2
        case .goal: return 3
        }
    }

    private var progressIndicator: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule()
                        .fill(index < stepsDone ? Color.white.opacity(0.6) : Color.white.opacity(0.14))
                        .frame(width: 38, height: 3)
                }
            }
            Text("Step \(stepsDone) of 3")
                .scaledFont(size: 12, weight: .medium)
                .foregroundStyle(.white.opacity(0.55))
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .animation(.smooth(duration: 0.4), value: stepsDone)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Setup, step \(stepsDone) of 3")
    }

    private func goalText(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }

    private func goalWheel(height: CGFloat) -> some View {
        Picker("Study time every day", selection: $dailyGoalMinutes) {
            ForEach(Array(stride(from: 15, through: 480, by: 15)), id: \.self) { minutes in
                Text(goalText(minutes)).tag(minutes)
            }
        }
        .pickerStyle(.wheel)
        .labelsHidden()
        .frame(height: height)
        .colorScheme(.dark)
        .haptic(.selection, trigger: dailyGoalMinutes)
    }

    // MARK: - Step 4: Daily study goal

    @ViewBuilder
    private func goalStepView(cardWidth: CGFloat, cardHeight: CGFloat) -> some View {
        if isCompact { compactGoal(cardHeight: cardHeight) } else { regularGoal(cardWidth: cardWidth, cardHeight: cardHeight) }
    }

    private var goalHeading: Text {
        Text("Set your ").foregroundStyle(.white) + Text("daily study goal").foregroundStyle(onboardingYellow)
    }

    /// The question and its wheel in the middle of the sheet, with the engineer in the bottom corner beside them.
    private func regularGoal(cardWidth: CGFloat, cardHeight: CGFloat) -> some View {
        ZStack {
            VStack(spacing: 0) {
                goalHeading
                    .scaledFont(size: 36, weight: .regular)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .padding(.bottom, 14)
                Text("How much time do you want to study every day? Fill it to light that day's streak flame.")
                    .scaledFont(size: 19).foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 18)
                goalWheel(height: 180)
                    .frame(width: 260)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

            Image("racer_license_tablet")
                .resizable()
                .scaledToFit()
                // Narrow enough to stay clear of the wheel, and short of the button along the bottom
                .frame(maxWidth: max(0, cardWidth / 2 - 162), maxHeight: min(300, cardHeight * 0.46), alignment: .bottomTrailing)
                .padding(.trailing, 24)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func finish() {
        let nationality = curriculum == "NGSS" ? "USA" : (curriculum == "International Baccalaureate" ? "International" : "India")
        onMonogramSeedChosen(monogramSeed)
        onAvatarChosen(avatar)
        onSave(name.trimmingCharacters(in: .whitespacesAndNewlines), academicYear, nationality, curriculum)
        // The daily goal belongs to the profile that was just made
        UserDefaults.standard.set(dailyGoalMinutes, forKey: "learner_daily_goal_minutes")
        ProfileStore.shared.captureActive()
        onDismiss?()
        dismiss()
    }

    // MARK: - Compact width (iPhone)
    // The same steps, stacked: picture above, content at full width, scrolling when the text is large.
    // Each leaves room at the top for Back and at the bottom for the Next button laid over the sheet.

    /// The waving driver, then Welcome, the line under it and Get Started.
    private func compactWelcome(cardHeight: CGFloat) -> some View {
        VStack(spacing: 14) {
            Spacer(minLength: 12)
            Image("racer_welcome_waving")
                .resizable()
                .scaledToFit()
                .frame(maxHeight: min(260, cardHeight * 0.42))
                .accessibilityHidden(true)
            Text("Welcome")
                .scaledFont(size: 46, weight: .bold)
                .foregroundStyle(AppTheme.typographyYellow)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("Litmus: Focus, Explain, Revise")
                .scaledFont(size: 19, weight: .semibold)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Spacer().frame(height: 18)
            Button {
                withAnimation(.smooth(duration: 0.35)) { currentStep = .name }
            } label: {
                Text("Get Started")
                    .scaledFont(size: 17, weight: .semibold)
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 36)
                    .padding(.vertical, 4)
            }
            .litmusProminentGlassButton()
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(AppTheme.accent)
            Spacer(minLength: 12)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The name field and the pictures, six to a row.
    private func compactName(cardWidth: CGFloat) -> some View {
        // Six pictures and their gaps fit the card's width inside its 24-point margins
        let pictureSize = min(64, max(44, (cardWidth - 48 - 60) / 5))
        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                (Text("What should I call ").foregroundStyle(.white) + Text("you").foregroundStyle(onboardingYellow) + Text("?").foregroundStyle(.white))
                    .scaledFont(size: 28, weight: .regular)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 14)
                HStack {
                    TextField("Your Name", text: $name)
                        .scaledFont(size: 18)
                        .foregroundStyle(.white)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.next)
                        .onSubmit { advanceFromName() }
                    if !name.isEmpty {
                        Button { name = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.5))
                        }
                        .accessibilityLabel("Clear name")
                    }
                }
                .padding(.horizontal, 20)
                .frame(height: 52)
                .frame(maxWidth: .infinity)
                .litmusGlass(interactive: true, in: Capsule())
                (Text("Choose your ").foregroundStyle(.white) + Text("profile picture").foregroundStyle(onboardingYellow))
                    .scaledFont(size: 28, weight: .regular)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 28)
                    .padding(.bottom, 12)
                avatarGrid(columnCount: 5, size: pictureSize)
            }
            .padding(.horizontal, 24)
            .padding(.top, 104)
            .padding(.bottom, 120)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    /// The tablet picture, then the curriculum chips two to a row and the grade chips.
    private func compactEducation(cardWidth: CGFloat) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                // No picture here, so everything fits above Next
                (Text("A bit more about your ").foregroundStyle(.white) + Text("Education").foregroundStyle(onboardingYellow))
                    .scaledFont(size: 28, weight: .regular)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 18)
                Text("Which curriculum do you follow?")
                    .scaledFont(size: 17).foregroundStyle(.white)
                    .padding(.bottom, 12)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], alignment: .leading, spacing: 18) {
                    ForEach(availableCurriculums, id: \.self) { item in
                        let offered = item == "NCERT"
                        chip(item == "International Baccalaureate" ? "International\nBaccalaureate" : item, selected: curriculum == item, width: nil) {
                            if offered { curriculum = item }
                        }
                        .opacity(offered ? 1 : 0.45)
                        .disabled(!offered)
                        .overlay(alignment: .top) {
                            if !offered { comingSoonTag.offset(y: -10) }
                        }
                        .accessibilityLabel(offered ? item : "\(item), coming soon")
                    }
                }
                .padding(.top, 10)
                .padding(.bottom, 26)
                Text("Which grade are you in?")
                    .scaledFont(size: 17).foregroundStyle(.white)
                    .padding(.bottom, 12)
                HStack(spacing: 12) {
                    ForEach(9...10, id: \.self) { grade in
                        chip(ordinal(grade), selected: academicYear == "Grade \(grade)", width: nil) {
                            academicYear = "Grade \(grade)"
                        }
                    }
                }
                .padding(.bottom, 26)
            }
            .padding(.horizontal, 24)
            .padding(.top, 104)
            .padding(.bottom, 120)
        }
    }

    private func compactGoal(cardHeight: CGFloat) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                goalHeading
                    .scaledFont(size: 28, weight: .regular)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 14)
                Text("How much time do you want to study every day? Fill it to light that day's streak flame.")
                    .scaledFont(size: 17).foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 18)
                goalWheel(height: 180)
                Image("racer_license_tablet")
                    .resizable()
                    .scaledToFit()
                    .frame(height: min(180, cardHeight * 0.25))
                    .padding(.top, 20)
                    .accessibilityHidden(true)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            // Room for Back and the progress bar above, and the button below; the content sits in the middle of the rest
            .padding(.top, 96)
            .padding(.bottom, 108)
            .frame(minHeight: cardHeight, alignment: .center)
        }
    }

    private var onboardingYellow: Color { AppTheme.focusGold }

    private func ordinal(_ n: Int) -> String { "\(n)th" }

    /// The small "Coming Soon" tag laid across the top edge of a curriculum chip that has no content yet.
    private var comingSoonTag: some View {
        Text("Coming Soon")
            .scaledFont(size: 11, weight: .semibold)
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color(white: 0.22), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.25), lineWidth: 0.5))
            .fixedSize()
            .accessibilityHidden(true)
    }

    /// `width` nil fills the room it is given (a phone, where the chips share the row evenly and line up with the margins)
    private func chip(_ title: String, selected: Bool, width: CGFloat?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .scaledFont(size: 16)
                .foregroundStyle(.white.opacity(selected ? 1 : 0.8))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 8)
                .frame(width: width, height: 40)  // the glass style adds its own padding: about 50 pt in all, a standard control
                .frame(maxWidth: width == nil ? .infinity : nil)
        }
        .litmusGlassStyle(prominent: selected)
        .buttonBorderShape(.capsule)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func onboardingButton(_ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .scaledFont(size: 18, weight: .medium)
                .foregroundStyle(.white)
                .frame(width: 120, height: 40)
        }
        .litmusProminentGlassButton()
        .buttonBorderShape(.capsule)
        .tint(AppTheme.accent)
        .disabled(!enabled)
    }
}

