//
//  TimerSetupView.swift
//  Prototype
//
//  Exact 1:1 Implementation of Figma Node 589:4885 (Choose Your Timer).
//  Adheres to Apple HIG and user skills:
//  - Strictly NO track selection (as specified by user & Figma 589:4885).
//  - Title: "Choose Your Timer" ("Timer" in bright racing red).
//  - A fifth tile, Custom Timer (SF Symbol "timer"): the hours and minutes wheels show only while it is chosen.
//  - 4 Pirelli Tyre Presets:
//    1. SOFT (15 min - SOFT · QUICK STINT)
//    2. MEDIUM (25 min - MEDIUM · STANDARD FOCUS)
//    3. HARD (45 min - HARD · DEEP STUDY SESSION)
//    4. INTERMEDIATE (60 min - INTERMEDIATE · FULL CHAPTER)
//  - Selected state: 3pt solid red rounded border.
//  - Action buttons: "Skip timer" (gray) & "Begin" (blue).
//

import SwiftUI

public struct TimerSetupView: View {
    @Binding public var selectedCircuit: Circuit
    @Binding public var focusMinutes: Double
    @Binding public var selectedTyre: TyreCompound
    public var onLightsOut: () -> Void
    public var onSkipTimer: (() -> Void)? = nil
    /// A timer suggested for the chosen topic, with the reason shown beside it.
    public var recommendation: TimerRecommendation? = nil
    public var topicTitle: String = ""
    /// Opens the chapter covers: behind "No topic chosen" and behind "Change" beside a chosen topic
    public var onChooseTopic: (() -> Void)? = nil
    /// The x beside a chosen topic: the timer then runs without one
    var onRemoveTopic: (() -> Void)? = nil
    /// Set while no topic is chosen: Begin asks first, and this is its "Choose Topic"
    var onChooseTopicToBegin: (() -> Void)? = nil
    @State private var asksForTopic = false

    // The four tyre presets; the fifth tile sets a custom time
    public struct PresetStrategy: Identifiable {
        public let id: String
        public let compound: TyreCompound
        public let letter: String
        public let color: Color
        public let minutes: Int
        public let title: String
        public let subtitle: String
        public let assetName: String
    }

    private let presets: [PresetStrategy] = [
        PresetStrategy(
            id: "soft",
            compound: .soft,
            letter: "S",
            color: Color(red: 255/255, green: 24/255, blue: 36/255),
            minutes: 15,
            title: "15 min",
            subtitle: "Soft · Quick stint",
            assetName: "tyre_soft"
        ),
        PresetStrategy(
            id: "medium",
            compound: .medium,
            letter: "M",
            color: Color(red: 255/255, green: 210/255, blue: 0/255),
            minutes: 25,
            title: "25 min",
            subtitle: "Medium · Standard focus",
            assetName: "tyre_medium"
        ),
        PresetStrategy(
            id: "hard",
            compound: .hard,
            letter: "H",
            color: Color.white,
            minutes: 45,
            title: "45 min",
            subtitle: "Hard · Deep study session",
            assetName: "tyre_hard"
        ),
        PresetStrategy(
            id: "inter",
            compound: .intermediate,
            letter: "I",
            color: Color(red: 57/255, green: 181/255, blue: 74/255),
            minutes: 60,
            title: "60 min",
            subtitle: "Intermediate · Full chapter",
            assetName: "tyre_inter"
        )
    ]


    public init(
        selectedCircuit: Binding<Circuit> = .constant(.litmus),
        focusMinutes: Binding<Double>,
        selectedTyre: Binding<TyreCompound>,
        onLightsOut: @escaping () -> Void,
        onSkipTimer: (() -> Void)? = nil,
        recommendation: TimerRecommendation? = nil,
        topicTitle: String = "",
        onChooseTopic: (() -> Void)? = nil,
        onRemoveTopic: (() -> Void)? = nil,
        onChooseTopicToBegin: (() -> Void)? = nil
    ) {
        self.onChooseTopicToBegin = onChooseTopicToBegin
        self._selectedCircuit = selectedCircuit
        self._focusMinutes = focusMinutes
        self._selectedTyre = selectedTyre
        self.onLightsOut = onLightsOut
        self.onSkipTimer = onSkipTimer
        self.recommendation = recommendation
        self.topicTitle = topicTitle
        self.onChooseTopic = onChooseTopic
        self.onRemoveTopic = onRemoveTopic
    }

    /// Begin: with no topic chosen, choosing one is offered first
    private func begin() {
        if onChooseTopicToBegin != nil { asksForTopic = true } else { onLightsOut() }
    }

    private func updateCompoundForMinutes(_ mins: Int) {
        if mins <= 15 { selectedTyre = .soft }
        else if mins <= 25 { selectedTyre = .medium }
        else if mins <= 45 { selectedTyre = .hard }
        else if mins <= 60 { selectedTyre = .intermediate }
        else { selectedTyre = .wet }
    }

    private func setWheel(hours: Int, minutes: Int) {
        let total = min(max(hours * 60 + minutes, 1), 180)
        focusMinutes = Double(total)
        updateCompoundForMinutes(total)
    }

    private var wheelHours: Binding<Int> {
        Binding(get: { Int(focusMinutes) / 60 },
                set: { setWheel(hours: $0, minutes: Int(focusMinutes) % 60) })
    }

    private var wheelMinutes: Binding<Int> {
        Binding(get: { Int(focusMinutes) % 60 },
                set: { setWheel(hours: Int(focusMinutes) / 60, minutes: $0) })
    }

    /// The Custom Timer tile was tapped. A time that no preset offers is custom too.
    @State private var customTapped = false
    /// On an iPhone the wheels open in a sheet that grows out of the Custom tile, as a chapter's topics do on Home
    @State private var showCustomSheet = false
    @Namespace private var customZoom
    @Environment(\.appReduceMotion) private var reduceMotion
    private var isCustom: Bool { customTapped || !presets.contains { $0.minutes == Int(focusMinutes) } }

    private var customDuration: String {
        let total = Int(focusMinutes)
        if total < 60 { return "\(total) min" }
        return total % 60 == 0 ? "\(total / 60) h" : "\(total / 60) h \(total % 60) min"
    }

    private func selectStrategy(_ preset: PresetStrategy) {
        customTapped = false
        selectedTyre = preset.compound
        focusMinutes = Double(preset.minutes)
    }

    /// Compact width (iPhone): smaller type, tighter padding and a sideways-scrolling row of tyres.
    /// Regular width (iPad) keeps the Figma layout exactly.
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// A large iPhone held sideways (Air, Plus, Pro Max) has a regular width but is as low as any other iPhone: the iPad card
    /// does not fit there, so it gets the phone layout too
    private var isCompact: Bool { sizeClass == .compact || (verticalSizeClass == .compact && !isDuo) }
    /// An iPhone on its side
    private var isSideways: Bool { verticalSizeClass == .compact && isCompact && !isDuo }
    /// The tyre in each box
    private var badgeSize: CGFloat { isDuo ? 56 : isSideways ? 64 : 80 }
    /// The Duo's screens are wide and short, so its tiles are square, with a smaller badge and tighter spacing
    private var isDuo: Bool { DeviceKind.isDuo }
    /// An iPad held upright, where five boxes in one row are too narrow to be squarish
    @State private var isTallPad = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var bodyWidth: CGFloat = .infinity
    /// The open Duo held upright is too narrow for five squares in a row
    private var usesGrid: Bool { isCompact || (isDuo && bodyWidth < 720) }

    public var body: some View {
        ScrollViewReader { proxy in
            timerBody
                .sheet(isPresented: $showCustomSheet) {
                    customSheet
                        .zoomsOpen(from: "customTimer", in: customZoom)
                        .presentationDetents([.height(400)])
                        .presentationCornerRadius(36)
                }
                // Choosing Custom Timer opens the wheels below the tiles, where they could be out of sight: the page moves
                // to them, so the next step (set the hours and minutes) is on screen and the choice is not left unexplained
                .onChange(of: isCustom) { _, nowCustom in
                    guard nowCustom else { return }
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(350))
                        withAnimation(AppMotionSystem.smooth) { proxy.scrollTo("customWheel", anchor: .center) }
                    }
                }
        }
    }

    /// What the "no topic" button shows. On a phone it runs the full width of the tiles below, like the chosen topic it
    /// turns into, and is as tall as that row: 56 in this layout, which a phone draws at 85 % (`scaledToDevice`), so
    /// about 48 pt under a finger (a button needs 44). Where the words do not fit on one line (large text, narrow
    /// screens) they stack instead of being squeezed
    private var noTopicPill: some View {
        let book = Image(systemName: "book")
        let state = Text("No topic chosen").foregroundStyle(Color(white: 0.75))
        let action = Text("Choose Topic").foregroundStyle(AppTheme.focusGold)
        let chevron = Image(systemName: "chevron.right")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Color(white: 0.6))
        let shape = isCompact ? AnyShape(RoundedRectangle(cornerRadius: 28, style: .continuous)) : AnyShape(Capsule())
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                book
                state
                if isCompact { Spacer(minLength: 8) }
                action
                chevron
            }
            HStack(spacing: 10) {
                book
                VStack(alignment: .leading, spacing: 2) {
                    state
                    action
                }
                Spacer(minLength: 8)
                chevron
            }
        }
        // The open Duo has room for one line; left to fit itself there, the pill stacks the words too tightly
        .fixedSize(horizontal: isDuo && !isCompact, vertical: false)
        .scaledFont(size: isCompact ? 16 : 22, weight: .semibold)
        .foregroundStyle(Color(white: 0.75))
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        // 52 keeps it at 44 pt on an iPad mini, which also draws at 85 %
        .frame(maxWidth: isCompact ? .infinity : nil, minHeight: isCompact ? 56 : 52)
        .background(Color.white.opacity(0.08), in: shape)
        .overlay(shape.stroke(Color.white.opacity(0.25), lineWidth: 1))
        .contentShape(shape)
    }

    private var timerBody: some View {
        VStack {
            // Keeps the card clear of the tab bar on the smaller iPads; a phone has no card, so the page starts near the top
            if !isCompact { Spacer(minLength: 56) }

            // Main Figma 589:4885 Card
            // Sideways a phone is short, so the rows stand closer: everything down to Begin shows above the tab bar
            VStack(alignment: .leading, spacing: isSideways ? 14 : 32) {
                // Header: Choose Your Timer
                if isCompact {
                    Text("\(Text("Choose Your ").foregroundStyle(Color.white))\(Text("Timer").foregroundStyle(AppTheme.focusGold))")
                        .scaledFont(size: 40, weight: .bold)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                HStack(spacing: 0) {
                    Text("Choose Your ")
                        .scaledFont(size: 48, weight: .bold)
                        .foregroundStyle(Color.white)
                    
                    Text("Timer")
                        .scaledFont(size: 48, weight: .bold)
                        .foregroundStyle(AppTheme.focusGold)
                    
                    Spacer()
                }
                }

                if !topicTitle.isEmpty {
                    // The topic stays a label; changing it is its own standard button beside it (HIG: a control looks
                    // like a control and is not mixed into a label).
                    // The closed Duo held upright is too narrow for both on one line (the topic broke into six), so Change
                    // goes under it there
                    let topicRow = isDuo && isCompact && verticalSizeClass != .compact
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
                    topicRow {
                        HStack(spacing: isCompact ? 12 : 10) {
                            Image(systemName: "book.fill")
                                .foregroundStyle(AppTheme.focusGold)
                            let line = Text("\(Text("Studying  ").foregroundStyle(Color(white: 0.75)))\(Text(topicTitle).foregroundStyle(AppTheme.focusGold))")
                            if isCompact || isDuo {
                                // One line when the topic fits beside "Studying". A longer one gets the pill's whole width under a small
                                // "Studying", on as many lines as it needs, never cut off with dots; the pill grows with it
                                ViewThatFits(in: .horizontal) {
                                    line.lineLimit(1)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Studying")
                                            .scaledFont(size: 14, weight: .medium)
                                            .foregroundStyle(Color(white: 0.75))
                                        Text(topicTitle)
                                            .foregroundStyle(AppTheme.focusGold)
                                            .multilineTextAlignment(.leading)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            } else {
                                // One line on iPad, like the "No topic chosen" pill, so the page does not move when a topic is chosen
                                // (a long topic shrinks a little first)
                                line.lineLimit(1).minimumScaleFactor(0.7).truncationMode(.tail)
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Studying \(topicTitle)")
                        .frame(maxWidth: isCompact ? .infinity : nil, alignment: .leading)
                        .modifier(TrailingRemoveButton(remove: onRemoveTopic, size: isCompact ? 52 : 44))
                        .scaledFont(size: isCompact ? 17 : 22, weight: .semibold)
                        .padding(.leading, isCompact ? 16 : 20)
                        .padding(.trailing, onRemoveTopic == nil ? 20 : 4)
                        .padding(.vertical, 10)
                        // As tall as the "No topic chosen" pill on a phone, so picking a topic does not move the page
                        .frame(maxWidth: isCompact ? .infinity : nil, minHeight: isCompact ? 56 : nil, alignment: .leading)
                        .background(AppTheme.focusGold.opacity(0.14), in: isCompact ? AnyShape(RoundedRectangle(cornerRadius: 24, style: .continuous)) : AnyShape(Capsule()))
                        .overlay((isCompact ? AnyShape(RoundedRectangle(cornerRadius: 24, style: .continuous)) : AnyShape(Capsule())).stroke(AppTheme.focusGold.opacity(0.5), lineWidth: 1))

                        if let change = onChooseTopic {
                            Button(action: change) {
                                Text("Change")
                                    .scaledFont(size: isCompact ? 16 : 20, weight: .semibold)
                                    .padding(.horizontal, 6)
                                    // As tall as Begin on a phone, where the 85 % drawing would leave it under 44 pt
                                    .padding(.vertical, isCompact ? 4 : 0)
                            }
                            .litmusGlassButton()
                            .buttonBorderShape(.capsule)
                            .controlSize(.large)
                            .fixedSize()
                            .accessibilityLabel("Change topic")
                            // Leaving to pick another topic would take the learner off the tour's timer step
                            .disabled(CoachDemo.isRunning)
                            .opacity(CoachDemo.isRunning ? 0.4 : 1)
                        }
                    }
                    .padding(.top, isSideways ? 0 : -16)
                } else if let onChooseTopic {
                    // No topic yet: say so here, with the way to pick one
                    Button(action: onChooseTopic) {
                        noTopicPill
                    }
                    .buttonStyle(.pressSpring)
                    .padding(.top, isSideways ? 0 : -16)
                    .accessibilityLabel("No topic chosen. Choose a topic")
                }

                // The four presets and Custom Timer
                if usesGrid {
                    // The same boxes as on iPad, in a grid: two across in portrait, four across in landscape
                    // (five choices, so the last row is only partly filled), and all five on an iPhone in landscape
                    let across = !isCompact ? 3 : isSideways ? 5 : verticalSizeClass == .compact ? 4 : 2
                    let tiles: [AnyView] = presets.map { AnyView(presetCard($0)) } + [AnyView(customCard)]
                    // The Duo keeps one gap both ways between its boxes
                    Grid(horizontalSpacing: 14, verticalSpacing: isDuo ? 14 : 22) {
                        ForEach(Array(stride(from: 0, to: tiles.count, by: across)), id: \.self) { start in
                            GridRow {
                                ForEach(0..<across, id: \.self) { column in
                                    if start + column < tiles.count {
                                        tiles[start + column]
                                    } else {
                                        Color.clear
                                    }
                                }
                            }
                        }
                    }
                    .padding(.top, 8)
                } else if isTallPad && !isDuo {
                    // Three over two, each box the shape it is in landscape
                    let tiles: [AnyView] = presets.map { AnyView(presetCard($0)) } + [AnyView(customCard)]
                    VStack(spacing: 20) {
                        ForEach([0..<3, 3..<tiles.count], id: \.lowerBound) { row in
                            HStack(spacing: 20) {
                                ForEach(row, id: \.self) { index in
                                    tiles[index]
                                        .frame(maxWidth: 190)
                                        .frame(height: typeSize.isAccessibilitySize ? nil : 200)
                                }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    HStack(spacing: isDuo ? 12 : 20) {
                        ForEach(presets) { preset in
                            presetCard(preset)
                        }
                        customCard
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }

                // The wheels open out of the Custom tile and fold back into it, as the chapters do on Home
                Group {
                    if isCustom && !isCompact {
                        customWheel
                            .id("customWheel")
                            .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.85, anchor: .top)))
                    }
                }
                .animation(reduceMotion ? .easeInOut(duration: 0.2) : AppMotionSystem.smooth, value: isCustom)

                // Action Buttons Row: "Skip timer" & "Begin"
                HStack(spacing: isCompact ? 14 : 18) {
                    Spacer()

                    // Skip Timer Button (Official Apple Bordered)
                    Button {
                        onSkipTimer?()
                    } label: {
                        Text("Skip timer")
                            .scaledFont(size: 17, weight: .semibold)
                            .lineLimit(1)
                            .padding(.horizontal, isCompact ? 14 : 24)
                            .padding(.vertical, 4)
                    }
                    .litmusGlassButton()
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .tint(Color.white.opacity(0.85))
                    .accessibilityLabel("Skip Timer and enter Team Radio")

                    // Begin Button (Official Apple Bordered Prominent)
                    Button {
                        begin()
                    } label: {
                        Text("Begin")
                            .scaledFont(size: 17, weight: .semibold)
                            .lineLimit(1)
                            .padding(.horizontal, isCompact ? 22 : 32)
                            .padding(.vertical, 4)
                    }
                    .litmusProminentGlassButton()
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .tint(AppTheme.accent)
                    .accessibilityLabel("Begin Focus Stint")
                    // Choices about something just pressed go in an action sheet, not an alert (HIG, Action sheets). It opens
                    // from Begin; where it is a popover a tap outside cancels, elsewhere the system adds Cancel
                    .confirmationDialog("Choose a Study Topic", isPresented: $asksForTopic, titleVisibility: .visible) {
                        Button("Choose Topic") { onChooseTopicToBegin?() }
                            .keyboardShortcut(.defaultAction)
                        Button("Start Without Topic") { onLightsOut() }
                    } message: {
                        Text("\(customDuration) timer. You\u{2019}ll explain it when it ends.")
                    }

                    Spacer()
                }
                // On a phone the buttons sit close under the last tile (the stack's own 32 pt gap is pulled in to 16)
                .padding(.top, isSideways ? 0 : isCompact ? -16 : 8)
            }
            .haptic(.selection, trigger: selectedTyre)
            .modifier(TimerCardChrome(enabled: !isCompact))
            .frame(maxWidth: 1040)
            .coachTarget(.timerCard, cornerRadius: isCompact ? 22 : 32)

            if !isCompact { Spacer() }
        }
        // A phone's page starts under the top buttons and runs down, instead of floating in the middle
        // Sideways the heading stands level with the settings button beside it
        .padding(.top, isSideways ? 6 : isCompact ? 8 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, isCompact ? 4 : isDuo ? 12 : 24)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { bodyWidth = $0 }
        .onGeometryChange(for: Bool.self) { $0.size.height > $0.size.width } action: { isTallPad = $0 && !isCompact }
        .onAppear {
            if focusMinutes <= 0 {
                focusMinutes = 45
            }
            if let matching = presets.first(where: { $0.minutes == Int(focusMinutes) }) {
                selectedTyre = matching.compound
            }
        }
    }

    /// The wheels in their own sheet (iPhone): close at the top left like a chapter's topics, the chosen time in the title
    private var customSheet: some View {
        NavigationStack {
            VStack(spacing: 18) {
                customWheel
                // Straight to the session: choosing the time and starting are one step, as in the Clock app's timer.
                // The sheet closes first, so the start lights do not appear behind it
                Button {
                    showCustomSheet = false
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(450))
                        begin()
                    }
                } label: {
                    Text("Begin")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        // The Duo's glass button adds its own padding: 22 makes it a 50 pt button, not 66
                        .frame(height: isDuo ? 22 : 38)
                }
                .litmusProminentGlassButton()
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .tint(AppTheme.accent)
                .accessibilityLabel("Begin \(customDuration) focus session")
                .padding(.horizontal, 24)
            }
            .padding(.top, 8)
            // The closed Duo keeps a column free on the right of the sheet; the wheels and Begin sit under the close
            // button, so they are centred on the whole sheet instead of leaning left
            .ignoresSafeArea(.container, edges: isDuo ? .horizontal : [])
            .navigationTitle("Custom Timer")
            .navigationBarTitleDisplayMode(.inline)
            .containerBackground(for: .navigation) { AppBackground(showsLaunchBackdrop: false) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { showCustomSheet = false } label: { Image(systemName: "xmark") }
                        .tint(.white)
                        .accessibilityLabel("Close")
                }
            }
        }
        .tint(.white)
        .preferredColorScheme(.dark)
    }

    /// Hours and minutes, like the Clock app's timer
    private var customWheel: some View {
        VStack(spacing: 10) {
            HStack {
                Spacer()
                HStack(spacing: 8) {
                    Picker("Hours", selection: wheelHours) {
                        ForEach(0...3, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.wheel)
                    .frame(width: 70, height: 120)
                    .clipped()
                    Text("hr").scaledFont(size: 15, weight: .medium).foregroundStyle(Color(white: 0.6))
                    Picker("Minutes", selection: wheelMinutes) {
                        ForEach(0...59, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.wheel)
                    .frame(width: 70, height: 120)
                    .clipped()
                    Text("min").scaledFont(size: 15, weight: .medium).foregroundStyle(Color(white: 0.6))
                }
                .environment(\.colorScheme, .dark)
                .padding(.horizontal, 24)
                .padding(.vertical, 8)
                .litmusGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(0.18), lineWidth: 0.75)
                )
                Spacer()
            }
        }
    }


    // MARK: - Phone rows

    /// The tyre badge at a smaller size for a row
    private func rowBadge(_ preset: PresetStrategy) -> some View {
        ZStack {
            Circle().fill(Color(white: 0.10)).frame(width: 80, height: 80)
            Circle().stroke(Color(white: 0.22), lineWidth: 8).frame(width: 72, height: 72)
            Circle().stroke(preset.color, lineWidth: 5).frame(width: 58, height: 58)
            Text(preset.letter).font(.system(size: 26, weight: .bold)).foregroundStyle(preset.color)
        }
        .frame(width: 80, height: 80)
        .scaleEffect(0.8)
        .frame(width: 64, height: 64)
    }

    /// One strategy as a full-width row on a phone: badge, minutes and purpose, and a tick when chosen
    private func presetRow(_ preset: PresetStrategy) -> some View {
        // Always ringed: Begin starts this time, so it is never chosen out of sight
        let isSelected = !isCustom && selectedTyre == preset.compound && Int(focusMinutes) == preset.minutes
        let recommended = recommendation?.minutes == preset.minutes
        return Button {
            withAnimation(reduceMotion ? .easeInOut(duration: 0.18) : AppMotionSystem.snappy) { selectStrategy(preset) }
        } label: {
            HStack(spacing: 14) {
                rowBadge(preset)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(preset.title).scaledFont(size: 21, weight: .semibold).foregroundStyle(.white)
                        if recommended {
                            Text("Recommended")
                                .scaledFont(size: 12, weight: .semibold)
                                .foregroundStyle(.black.opacity(0.85))
                                .lineLimit(1)
                                .fixedSize()
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(AppTheme.focusGold, in: Capsule())
                        }
                    }
                    Text(preset.subtitle).scaledFont(size: 15, weight: .medium).foregroundStyle(.white.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(AppTheme.accent)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
            .litmusGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(isSelected ? AppTheme.accent : Color.white.opacity(0.18), lineWidth: isSelected ? 3 : 0.75)
            )
        }
        .buttonStyle(.cardPressSpring)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityLabel("Select \(preset.title) tyre strategy\(recommended ? ", recommended for your topic" : "")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// The custom time as a full-width row on a phone
    private var customRow: some View {
        Button {
            withAnimation(reduceMotion ? .easeInOut(duration: 0.18) : AppMotionSystem.snappy) { customTapped = true }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "timer")
                    .font(.system(size: 38, weight: .medium))
                    .foregroundStyle(AppTheme.focusGold)
                    .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Custom Timer").scaledFont(size: 21, weight: .semibold).foregroundStyle(.white)
                    Text(isCustom ? customDuration : "Set your own time")
                        .scaledFont(size: 15, weight: .medium).foregroundStyle(.white.opacity(0.75))
                }
                Spacer(minLength: 8)
                if isCustom {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(AppTheme.accent)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
            .litmusGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(isCustom ? AppTheme.accent : Color.white.opacity(0.18), lineWidth: isCustom ? 3 : 0.75)
            )
        }
        .buttonStyle(.cardPressSpring)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityLabel(isCustom ? "Custom Timer, \(customDuration)" : "Custom Timer")
        .accessibilityAddTraits(isCustom ? .isSelected : [])
    }

    /// The fifth tile: a time of the learner's own, with the timer symbol where the others have a tyre.
    /// Tiles are a little tighter on a phone, so Begin shows above the tab bar without scrolling
    private var customCard: some View {
        Button {
            withAnimation(reduceMotion ? .easeInOut(duration: 0.18) : AppMotionSystem.snappy) { customTapped = true }
            if isCompact { showCustomSheet = true }
        } label: {
            VStack(spacing: isDuo ? 8 : isCompact ? 12 : 14) {
                Image(systemName: "timer")
                    .font(.system(size: isDuo ? 40 : isSideways ? 44 : 52, weight: .medium))
                    .foregroundStyle(AppTheme.focusGold)
                    .frame(width: badgeSize, height: badgeSize)
                    .scaleEffect(isCustom && !reduceMotion ? 1.06 : 1.0)
                    .animation(reduceMotion ? nil : AppMotionSystem.snappy, value: isCustom)
                    .padding(.top, isDuo ? 0 : isCompact ? 4 : 8)
                VStack(spacing: 4) {
                    // One line at full size like the other tiles' minutes; two lines only where the tile is too narrow for
                    // that (portrait), rather than a shrunken or cut-off name
                    ViewThatFits(in: .horizontal) {
                        Text("Custom Timer").fixedSize()
                        Text("Custom\nTimer").multilineTextAlignment(.center)
                            .lineLimit(2)
                            // At the largest sizes "Custom" alone can be a little wider than the tile
                            .minimumScaleFactor(0.7)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .scaledFont(size: 19, weight: .semibold)
                    .foregroundStyle(Color.white)
                    Text(isCustom ? customDuration : "Set your own time")
                        .scaledFont(size: 13, weight: .medium)
                        .foregroundStyle(Color.white.opacity(0.75))
                        .lineLimit(3)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.bottom, isDuo ? 0 : isCompact ? 2 : 6)
            }
            .padding(.vertical, isDuo ? 8 : isCompact ? 12 : 16)
            .padding(.horizontal, isDuo ? 6 : 10)
            // Every tile is as tall as the tallest, so a two-line caption doesn't leave the row uneven, and starts at the top, so
            // the tyres and minutes line up across it
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isDuo || isTallPad ? .center : .top)
            .modifier(SquareTile(enabled: isDuo))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    // On the Duo the ring is drawn inside, so a chosen box is no larger than the others
                    .inset(by: isDuo ? (isCustom ? 1.5 : 0.375) : 0)
                    .stroke(isCustom ? AppTheme.accent : Color.white.opacity(0.18), lineWidth: isCustom ? 3 : 0.75)
            )
        }
        .glassCardButton(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .matchedTransitionSource(id: "customTimer", in: customZoom) { $0.clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous)) }
        .hoverEffect(.lift)
        .accessibilityLabel(isCustom ? "Custom Timer, \(customDuration)" : "Custom Timer")
        .accessibilityAddTraits(isCustom ? .isSelected : [])
    }

    /// One tyre strategy: the tyre badge, its minutes and what it is for, ringed in blue when chosen.
    @ViewBuilder
    private func presetCard(_ preset: PresetStrategy) -> some View {
        // Always ringed: Begin starts this time, so it is never chosen out of sight
        let isSelected = !isCustom && selectedTyre == preset.compound && Int(focusMinutes) == preset.minutes

        Button {
            withAnimation(reduceMotion ? .easeInOut(duration: 0.18) : AppMotionSystem.snappy) {
                selectStrategy(preset)
            }
        } label: {
            VStack(spacing: isDuo ? 8 : isCompact ? 12 : 14) {
                // Pirelli Tyre Icon Badge (matching Figma 589:4885)
                ZStack {
                    Circle()
                        .fill(Color(white: 0.10))
                        .frame(width: 80, height: 80)
                    
                    // Outer tyre sidewall
                    Circle()
                        .stroke(Color(white: 0.22), lineWidth: 8)
                        .frame(width: 72, height: 72)
                    
                    // Compound Color Ring
                    Circle()
                        .stroke(preset.color, lineWidth: 5)
                        .frame(width: 58, height: 58)
                    
                    // Compound Letter (SF Pro Display)
                    Text(preset.letter)
                        .scaledFont(size: 26, weight: .bold)
                        .foregroundStyle(preset.color)
                }
                .scaleEffect(isSelected && !reduceMotion ? 1.06 : 1.0)
                .animation(reduceMotion ? nil : AppMotionSystem.snappy, value: isSelected)
                .scaleEffect(badgeSize / 80)
                .frame(width: badgeSize, height: badgeSize)
                .padding(.top, isDuo ? 0 : isCompact ? 4 : 8)

                // Duration & Subtitle
                VStack(spacing: 4) {
                    Text(preset.title)
                        .scaledFont(size: 19, weight: .semibold)
                        .foregroundStyle(Color.white)
                    
                    Text(preset.subtitle)
                        .scaledFont(size: 13, weight: .medium)
                        .foregroundStyle(Color.white.opacity(0.75))
                        // Wraps to a second line at large text sizes instead of cutting the words off
                        .lineLimit(3)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.bottom, isDuo ? 0 : isCompact ? 2 : 6)
            }
            .padding(.vertical, isDuo ? 8 : isCompact ? 12 : 16)
            .padding(.horizontal, isDuo ? 6 : 10)
            // Every tile is as tall as the tallest, so a two-line caption doesn't leave the row uneven, and starts at the top, so
            // the tyres and minutes line up across it
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isDuo || isTallPad ? .center : .top)
            .modifier(SquareTile(enabled: isDuo))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .inset(by: isDuo ? (isSelected ? 1.5 : 0.375) : 0)
                    .stroke(
                        isSelected ?
                        AppTheme.accent :
                        Color.white.opacity(0.18),
                        lineWidth: isSelected ? 3 : 0.75
                    )
            )
        }
        .glassCardButton(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(.hoverEffect, RoundedRectangle(cornerRadius: 20, style: .continuous))
        .hoverEffect(.lift)
        .overlay(alignment: .top) {
            if recommendation?.minutes == preset.minutes {
                Text("Recommended")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(.black.opacity(0.85))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(AppTheme.focusGold, in: Capsule())
                    .offset(y: isDuo || isCompact ? -14 : -10)   // Duo and phone tiles are shorter: the label clears the tyre
                    .accessibilityHidden(true)   // the tile's own label says it
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .accessibilityLabel("Select \(preset.title) tyre strategy\(recommendation?.minutes == preset.minutes ? ", recommended for your topic" : "")")
        // The blue ring says which time is chosen; VoiceOver says it too
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}


/// A tile as tall as it is wide. At accessibility text sizes the words need the extra height, so it grows instead.
private struct SquareTile: ViewModifier {
    let enabled: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        if enabled && !typeSize.isAccessibilitySize {
            content.aspectRatio(1, contentMode: .fit)
        } else {
            content
        }
    }
}

/// The glass card around the timer choices on iPad. A phone has no card: the choices are the page, and it scrolls freely.
private struct TimerCardChrome: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled {
            content
                .padding(DeviceKind.isDuo ? 20 : 36)
                .litmusGlass(in: RoundedRectangle(cornerRadius: 32, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 32, style: .continuous)
                        .stroke(Color.white.opacity(0.18), lineWidth: 0.75)
                )
                .shadow(color: Color.black.opacity(0.35), radius: 24, y: 12)
        } else {
            content
        }
    }
}

/// The remove button at the end of the "Studying" pill. Its touch area is larger than the symbol and does not make the
/// pill any taller.
private struct TrailingRemoveButton: ViewModifier {
    let remove: (() -> Void)?
    let size: CGFloat

    func body(content: Content) -> some View {
        HStack(spacing: 4) {
            content
            if let remove {
                Button(action: remove) {
                    Image(systemName: "xmark.circle.fill")
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Color.white)
                        .frame(width: size, height: size)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, -12)
                .accessibilityLabel("Remove topic")
                // The tour's timer step needs its topic
                .disabled(CoachDemo.isRunning)
                .opacity(CoachDemo.isRunning ? 0.4 : 1)
            }
        }
    }
}
