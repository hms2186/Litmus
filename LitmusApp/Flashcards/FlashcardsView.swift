//
//  FlashcardsView.swift
//  The Revise, Study Deck and Flashcards screens, following the Figma frames: a 3D card carousel
//  with an orange selected card, a grid of chapter cards, and a stacked deck.
//

import SwiftUI
import UIKit
import Combine
import AVFoundation
import TipKit

// MARK: - Shared pieces

/// The coin: a gold rim, a bronze face and a $, one drawing used wherever coins appear.
struct CoinIcon: View {
    var size: CGFloat = 32
    var body: some View {
        ZStack {
            Circle().fill(AngularGradient(colors: [
                Color(red: 188/255, green: 144/255, blue: 62/255), Color(red: 255/255, green: 224/255, blue: 140/255),
                AppTheme.focusGold, Color(red: 175/255, green: 126/255, blue: 29/255),
                Color(red: 188/255, green: 144/255, blue: 62/255)], center: .center))
            Circle().fill(Color(red: 176/255, green: 119/255, blue: 13/255)).padding(size * 0.1)
            Text("$").font(.system(size: size * 0.52, weight: .bold, design: .rounded))
                .foregroundStyle(Color(red: 255/255, green: 224/255, blue: 140/255))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Set by a pushed screen that wants the tab bar out of the way while it is open.
struct HidesTabBarKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

struct CoinBadge: View {
    let count: Int
    /// A toolbar already puts its items on glass, so the badge adds none of its own there
    var inToolbar = true
    /// Nil leaves the height to the toolbar; the Explain screen sets it to match the settings button
    var height: CGFloat? = nil

    var body: some View {
        HStack(spacing: 8) {
            CoinIcon(size: height == nil ? 28 : 30)
            Text("\(count)")
                .font(.system(size: height == nil ? 20 : 22, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(AppTheme.focusGold)
                .contentTransition(.numericText())
                .animation(.smooth, value: count)
        }
        .padding(.horizontal, 14)
        .frame(height: height)
        .padding(.vertical, height == nil ? 6 : 0)
        .modifier(CoinBadgeGlass(enabled: !inToolbar))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) coins")
    }
}

/// The coin balance in a navigation bar: the same 44 pt glass capsule as on the other screens, with the bar's own
/// shared background hidden so it is not drawn twice.
struct CoinToolbarItem: ToolbarContent {
    let count: Int
    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) { CoinBadge(count: count, inToolbar: false, height: 48) }
            .sharedBackgroundVisibility(.hidden)
    }
}

/// Settings as a 44 pt round glass button with the `gear` symbol, like the one on the Explain screen.
struct GearToolbarItem: ToolbarContent {
    let action: () -> Void
    var body: some ToolbarContent {
        RoundToolbarItem(symbol: "gear", label: "Settings", placement: .topBarTrailing, symbolSize: 24, action: action)
    }
}

/// A 48 pt round glass button in a navigation bar, with the bar's own shared background hidden so it is not drawn twice.
struct RoundToolbarItem: ToolbarContent {
    let symbol: String
    let label: String
    let placement: ToolbarItemPlacement
    var symbolSize: CGFloat = 18
    let action: () -> Void
    private var button: some View {
        Button(action: action) {
            Label(label, systemImage: symbol).labelStyle(.iconOnly)
                .font(.system(size: symbolSize, weight: .semibold)).frame(width: 48, height: 48)
        }
        .litmusGlassButton().buttonBorderShape(.circle).tint(.white)
    }
    var body: some ToolbarContent {
        ToolbarItem(placement: placement) { button }.sharedBackgroundVisibility(.hidden)
    }
}

private struct CoinBadgeGlass: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled { content.litmusGlass(in: Capsule()) } else { content }
    }
}

private let deckOrange = Color(red: 255/255, green: 120/255, blue: 24/255)

/// The carousel from the Hints, Revise and Flashcards frames: the selected card is centred with an
/// orange border; neighbours sit behind it and can be dragged or tapped into place.
///
/// Kept cheap while the finger is down (see "Improving your app's performance"): the drag lives in `DeckStrip`, whose
/// body only moves, scales and tilts the cards; the cards themselves are `Equatable` faces that are not laid out
/// again until something they show changes.
struct DeckCarousel: View {
    let cards: [FlashcardCard]
    @Binding var index: Int
    var size = CGSize(width: 450, height: 380)
    /// Draws the whole carousel larger, text and all, where the screen has room to spare.
    var scale: CGFloat = 1
    var showsBulb = false
    /// Short cards (the hints) have nothing more to show full screen, so they leave the button out.
    var showsEnlarge = true
    /// The key pitfall is open: the bulb is filled and glows.
    var bulbOn = false
    var onBulb: () -> Void = {}
    /// A short screen has no room under the card, so the speed slider sits over its foot
    var sliderOnCard = false

    @StateObject private var narrator = CardNarrator()
    @State private var zoomed: ZoomImage?
    @State private var enlarged: FlashcardCard?
    /// The card grows into full screen and shrinks back into place (a zoom navigation transition)
    @Namespace private var enlargeNamespace
    @Namespace private var diagramNamespace
    @State private var showsRate = false
    @AppStorage(CardNarrator.rateKey) private var speechRate = Double(AVSpeechUtteranceDefaultSpeechRate)
    @Environment(\.appReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        DeckStrip(count: cards.count, index: index, size: size, reduceMotion: reduceMotion, onMove: move(to:)) { position, offset in
            face(for: cards[position], position: position, selected: offset == 0)
        }
        .frame(height: size.height + 40)
        .scaleEffect(scale)
        .frame(height: (size.height + 40) * scale)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) {
            if showsRate { rateControl.transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .onChange(of: index) { _, _ in narrator.stop(); showsRate = false }
        .onDisappear { narrator.stop(); showsRate = false }
        .environment(\.diagramZoom, diagramNamespace)
        .fullScreenCover(item: $zoomed) {
            ImageZoomView(image: $0).zoomsOpen(from: $0.id, in: diagramNamespace)
        }
        .fullScreenCover(item: $enlarged) {
            CardFullScreenView(card: $0)
                .zoomsOpen(from: $0.id, in: enlargeNamespace)
        }
        .haptic(.selection, trigger: index)
        .accessibilityElement(children: .contain)
        .accessibilityAdjustableAction { direction in
            move(to: direction == .increment ? index + 1 : index - 1)
        }
    }

    /// Siri's "Speaking Rate" slider: tortoise for slow, hare for fast. Shown once the speaker is tapped.
    private var rateControl: some View {
        HStack(spacing: 12) {
            Text("Reading speed")
                .scaledFont(size: 15, weight: .semibold)
                .foregroundStyle(.white)
                .fixedSize()
            Image(systemName: "tortoise.fill").foregroundStyle(.white.opacity(0.8))
            Slider(value: $speechRate, in: Double(CardNarrator.rateRange.lowerBound)...Double(CardNarrator.rateRange.upperBound)) { editing in
                if !editing { narrator.rateChanged() }
            }
            .tint(AppTheme.accent)
            Image(systemName: "hare.fill").foregroundStyle(.white.opacity(0.8))
        }
        .scaledFont(size: 19)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        // On the Duo the slider is as wide as the card, so their sides line up, and sits midway to the note under it
        .frame(maxWidth: DeviceKind.isDuo ? size.width * scale - (sliderOnCard ? 24 : 0) : 440)
        .litmusGlass(in: Capsule())
        .padding(.horizontal, DeviceKind.isDuo ? 0 : 16)
        .padding(.bottom, sliderOnCard ? 30 : (DeviceKind.isDuo ? -44 : -56))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Reading speed")
    }

    private func move(to target: Int) {
        guard cards.indices.contains(target) else { return }
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.45, extraBounce: 0.08)) { index = target }
    }

    /// The word being read, relative to the card's text (the narration starts with the title).
    private func bodySpokenRange(for card: FlashcardCard) -> NSRange? {
        guard narrator.narratingCardID == card.id, let range = narrator.spokenRange else { return nil }
        let offset = (card.title + ". ").utf16.count
        guard range.location >= offset else { return nil }
        return NSRange(location: range.location - offset, length: range.length)
    }

    private func face(for card: FlashcardCard, position: Int, selected: Bool) -> some View {
        DeckCardFace(
            card: card, position: position, count: cards.count, selected: selected, size: size,
            showsBulb: showsBulb, bulbOn: bulbOn, showsEnlarge: showsEnlarge,
            reading: selected && narrator.narratingCardID == card.id,
            spokenRange: selected ? bodySpokenRange(for: card) : nil,
            onSpeaker: {
                narrator.toggle(cardID: card.id, title: card.title, body: card.body)
                withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.3)) { showsRate = narrator.narratingCardID == card.id }
            },
            onEnlarge: { narrator.stop(); showsRate = false; enlarged = card },
            onZoom: { if let name = card.imageName { zoomed = ZoomImage(name: name, title: card.title) } },
            onBulb: onBulb,
            covered: sliderOnCard && selected && showsRate,
            short: sliderOnCard
        )
        .equatable()
        // Only the card itself is the zoom's source; on the whole strip it would clip the cards beside the front one
        .matchedTransitionSource(id: card.id, in: enlargeNamespace) { $0.clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous)) }
    }
}

/// Lays the cards along one continuous position (their slot plus the finger's drag), so scale, tilt and fade move
/// together with the finger and carry on smoothly into the spring when it lets go. Only this view's body runs per frame.
private struct DeckStrip<Face: View>: View {
    let count: Int
    let index: Int
    let size: CGSize
    let reduceMotion: Bool
    let onMove: (Int) -> Void
    @ViewBuilder let face: (_ position: Int, _ offset: Int) -> Face

    /// Lets go with a spring, so a drag that is not far enough settles back instead of snapping
    @GestureState(resetTransaction: Transaction(animation: .snappy(duration: 0.32))) private var drag: CGFloat = 0

    var body: some View {
        let step = size.width * 0.72
        ZStack {
            if count > 0 {
                ForEach(max(0, index - 2)...min(count - 1, index + 2), id: \.self) { position in
                    let offset = position - index
                    let pos = CGFloat(offset) + drag / step
                    let distance = min(abs(pos), 2)
                    face(position, offset)
                        .scaleEffect(1 - 0.1 * min(distance, 1) - 0.05 * max(0, distance - 1))
                        .rotation3DEffect(.degrees(reduceMotion ? 0 : Double(-pos) * 9), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                        .opacity(1 - 0.2 * Double(max(0, distance - 1)))
                        // Only the card in front is sharp; the ones behind it are soft
                        .blur(radius: reduceMotion ? 0 : 9 * min(distance, 1))
                        .offset(x: pos * step)
                        .zIndex(10 - Double(distance))
                        .onTapGesture { onMove(position) }
                        .accessibilityHidden(offset != 0)
                }
            }
        }
        .contentShape(Rectangle())
        // Alongside the text's own scrolling and the buttons, so a sideways swipe starts a move wherever the finger lands
        .simultaneousGesture(
            DragGesture(minimumDistance: 6)
                .updating($drag) { value, state, _ in
                    // Only a sideways drag moves the cards; up and down drags scroll the text
                    state = abs(value.translation.width) > abs(value.translation.height) ? value.translation.width : 0
                }
                .onEnded { value in
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    // Part of the way across, or a flick that would have carried it there
                    let reach = step * 0.14
                    let travel = abs(value.translation.width) > abs(value.predictedEndTranslation.width) * 0.5 ? value.translation.width : value.predictedEndTranslation.width
                    if travel < -reach { onMove(index + 1) }
                    else if travel > reach { onMove(index - 1) }
                }
        )
    }
}

/// One card. Every card has the same layout whether it is in front or beside it (only the front one scrolls and has
/// buttons), so a card changing place never changes what it looks like part-way through the move.
private struct DeckCardFace: View, Equatable {
    @Environment(\.appReduceMotion) private var reduceMotion
    /// On a phone the card is too narrow for the title beside the corner buttons, so the title sits under them.
    @Environment(\.horizontalSizeClass) private var sizeClass
    let card: FlashcardCard
    let position: Int
    let count: Int
    let selected: Bool
    let size: CGSize
    let showsBulb: Bool
    let bulbOn: Bool
    let showsEnlarge: Bool
    let reading: Bool
    let spokenRange: NSRange?
    let onSpeaker: () -> Void
    let onEnlarge: () -> Void
    let onZoom: () -> Void
    let onBulb: () -> Void
    /// The speed slider is lying over the foot of this card
    var covered = false
    /// The closed Duo on its side: the card fills a wide, short screen
    var short = false

    nonisolated static func == (a: DeckCardFace, b: DeckCardFace) -> Bool {
        a.card.id == b.card.id && a.position == b.position && a.count == b.count && a.selected == b.selected && a.size == b.size
            && a.covered == b.covered && a.short == b.short && a.showsBulb == b.showsBulb && a.bulbOn == b.bulbOn && a.showsEnlarge == b.showsEnlarge && a.reading == b.reading && a.spokenRange == b.spokenRange
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 34, style: .continuous) }

    var body: some View {
        content
            .frame(width: size.width, height: size.height)
            .background {
                // The shadow comes from a plain shape behind the card, not from the card's text and picture
                shape
                    .fill(Color(red: selected ? 0.10 : 0.07, green: selected ? 0.10 : 0.07, blue: selected ? 0.11 : 0.08))
            }
            .overlay(shape.stroke(Color.white.opacity(0.14), lineWidth: 1))
            .clipShape(shape)
    }

    /// Under the corner buttons on a phone's tall card; beside them where the card is wide, as on the Duo on its side
    private var titleUnderButtons: Bool { sizeClass == .compact && !short }
    private var titleSize: CGFloat {
        if short { return 22 }
        return sizeClass == .compact || DeviceKind.isDuo ? 26 : 32
    }

    private var content: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .topTrailing) {
                Text(card.title)
                    .scaledFont(size: titleSize, weight: .medium)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                    // Clear of the two round buttons in the corner: beside them on iPad, under them on a phone. The open
                    // Duo's card is narrower than an iPad's, so there the title keeps equal margins and stays centred
                    .padding(.leading, titleUnderButtons ? 8 : (showsEnlarge ? (DeviceKind.isDuo ? 122 : 44) : 62))
                    .padding(.trailing, titleUnderButtons ? 8 : (showsEnlarge ? (DeviceKind.isDuo ? 122 : 132) : 62))
                    .padding(.top, titleUnderButtons ? 56 : 0)
                    .frame(maxWidth: .infinity)
                // Laid out on every card (so a card moving to the front does not shift), but only the front one shows them
                Group {
                    HStack(spacing: 10) {
                        if showsEnlarge {
                            Button(action: onEnlarge) {
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 40, height: 40)
                            }
                            .litmusGlassButton()
                            .buttonBorderShape(.circle)
                            .accessibilityLabel("Full screen")
                        }
                        Button(action: onSpeaker) {
                            Image(systemName: reading ? "speaker.wave.2.fill" : "speaker.wave.2")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(reading ? AppTheme.focusGold : .white)
                                .frame(width: 40, height: 40)
                                .contentTransition(.symbolEffect(.replace))
                                .symbolEffect(.variableColor.iterative, isActive: reading && !reduceMotion)
                        }
                        .litmusGlassButton()
                        .buttonBorderShape(.circle)
                        .accessibilityLabel(reading ? "Stop reading this card" : "Read this card aloud")
                    }
                    // On the Duo the buttons sit as far from the card's side as from its top
                    .offset(x: DeviceKind.isDuo ? 0 : 6, y: -8)
                    .opacity(selected ? 1 : 0)
                    .allowsHitTesting(selected)
                    .accessibilityHidden(!selected)
                }
            }
            .padding(.top, 26)
            .padding(.horizontal, 18)
            Rectangle().fill(Color.white.opacity(0.35)).frame(height: 1).padding(.horizontal, 30)
            // The same text view on every card, so a card coming to the front keeps its wrapping, its gold words and its place;
            // only the front one scrolls
            NarratedText(text: card.body, keywords: card.keywords, spokenRange: spokenRange, fontSize: sizeClass == .compact ? 20 : 25,
                         imageName: card.imageName,
                         // A phone's card is narrow, so the picture needs more of its height to fill the width
                         imageMaxHeight: short ? size.height * 0.17 : max(128, size.height * (sizeClass == .compact && !DeviceKind.isDuo ? 0.36 : 0.27)),
                         imageLabel: ConceptDiagrams.accessibilityLabel(for: card.imageName, title: card.title), figureCaption: card.figureCaption,
                         onZoom: card.imageName == nil || !selected ? nil : onZoom, scrolls: selected)
            if covered {
                // The text stops above the slider rather than running under it
                Color.clear.frame(height: 68)
            } else {
                ZStack {
                    Text("\(position + 1)/\(count)")
                        .scaledFont(size: 18)
                        .foregroundStyle(.white.opacity(0.7))
                    if selected && showsBulb && card.pitfall != nil {
                        HStack {
                            Spacer()
                            Button(action: onBulb) {
                                Image(systemName: bulbOn ? "lightbulb.fill" : "lightbulb")
                                    .font(.system(size: 26))
                                    .foregroundStyle(AppTheme.focusGold)
                                    .shadow(color: AppTheme.focusGold.opacity(bulbOn ? 0.95 : 0), radius: 10)
                                    .shadow(color: Color(red: 255/255, green: 160/255, blue: 40/255).opacity(bulbOn ? 0.7 : 0), radius: 22)
                                    .frame(width: 44, height: 44)
                                    .contentTransition(.symbolEffect(.replace))
                                    .animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.35), value: bulbOn)
                            }
                            .accessibilityLabel("Show key pitfall to avoid")
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 12)
            }
        }
    }
}

// MARK: - Revise (Figma "Revise" and "Revise, key pitfall")

struct ReviseView: View {
    let cards: [FlashcardCard]
    let coins: Int
    let onDone: () -> Void

    @State private var index = 0
    @State private var showPitfall = false
    @State private var pitfallHeight: CGFloat = 0
    @State private var showSettings = false
    @State private var screenHeight: CGFloat = 834
    @State private var screenWidth: CGFloat = 1210
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// The card is as large as the screen allows while leaving room for the reading-speed slider under it,
    /// the pitfall panel when it is open, and the Done button.
    private var cardScale: CGFloat {
        if sizeClass == .compact { return 1 }      // a phone's card is sized to fit, not scaled
        let cardHeight: CGFloat = (showPitfall ? 380 : 520) + 40
        let reserved: CGFloat = showPitfall ? 490 : 370
        return min(1.15, max(0.8, (screenHeight - reserved) / cardHeight))
    }

    private var reviseCardSize: CGSize {
        if sizeClass == .compact {
            let available = screenHeight - (showPitfall ? 490 : 330)
            return CGSize(width: screenWidth - 44, height: min(showPitfall ? 340 : 560, max(320, available)))
        }
        return CGSize(width: 680, height: showPitfall ? 380 : 520)
    }

    var body: some View {
        NavigationStack {
        ZStack {
            AppBackground()
                .onGeometryChange(for: CGSize.self) { $0.size } action: { screenHeight = $0.height; screenWidth = $0.width }

            VStack(spacing: 0) {
                Spacer()

                DeckCarousel(cards: cards, index: $index, size: reviseCardSize, scale: cardScale, showsBulb: true, bulbOn: showPitfall) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { showPitfall.toggle() }
                }

                if showPitfall, let pitfall = cards[safe: index]?.pitfall {
                    pitfallPanel(pitfall)
                        .padding(.top, 8)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                Spacer()

                HStack {
                    if showPitfall { Spacer() }
                    doneButton
                    if showPitfall { Spacer().frame(width: 60) }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 44)
                .padding(.bottom, 8)

                if let card = cards[safe: index] {
                    FlashcardAccuracyNote(card: card.title)
                        .padding(.bottom, 8)
                }
            }
        }
        .navigationTitle("Revise")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Back, because it returns to the screen Revise was opened from. A full-screen cover has no back button of its
            // own, so this one uses the system's back symbol
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: { Image(systemName: "chevron.backward") }
                    .accessibilityLabel("Back")
            }
        }
        // The coin counter and Settings sit where they do on the other screens: the same capsule and 44 pt round button,
        // in the same corner, rather than in the navigation bar
        .toolbar {
            if DeviceKind.isDuo {
                ToolbarItem(placement: .topBarTrailing) { DuoCoinCount(coins: coins) }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gear") { showSettings = true }.tint(.white)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if !DeviceKind.isDuo { HStack(spacing: 12) {
                CoinCounter(count: coins)
                Button { showSettings = true } label: { Label("Settings", systemImage: "gear") }
                    .litmusGlassButton()
                    .buttonBorderShape(.circle)
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.white)
                    .tint(.white)
                    .font(.system(size: 20, weight: .medium))
                    .frame(width: 44, height: 44)
            }
            .padding(.top, 24)
            .padding(.trailing, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .ignoresSafeArea(edges: .top)
            }
        }
        }
        // Nothing here is typed. Opened after a typed answer, the screen was still laid out above a keyboard that had gone,
        // which squeezed the card up under the title and left the space below Done empty
        .ignoresSafeArea(.keyboard)
        .hidesStatusBarOnPad()
        .onChange(of: index) { _, _ in showPitfall = false }
        .fullScreenCover(isPresented: $showSettings) { SettingsView().hidesStatusBarOnPad() }
    }

    /// "Key Pitfall to Avoid": as wide as the card, tall enough for the whole text; longer text scrolls.
    private func pitfallPanel(_ pitfall: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Key Pitfall to Avoid")
                .scaledFont(size: 18, weight: .semibold)
                .foregroundStyle(Color(red: 255/255, green: 24/255, blue: 36/255))
            ScrollView(.vertical, showsIndicators: true) {
                Text(pitfall)
                    .scaledFont(size: 21)
                    .lineSpacing(4)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pitfallHeight = $0 }
            }
            .frame(height: min(max(pitfallHeight, 60), 150))
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(22)
        .frame(width: sizeClass == .compact ? screenWidth - 44 : 680, alignment: .leading)
        .litmusGlass(tint: Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(AppTheme.focusGold.opacity(0.5), lineWidth: 1.5))
    }

    private var doneButton: some View {
        Button(action: onDone) {
            Text("Done")
                .scaledFont(size: 18, weight: .medium)
                .foregroundStyle(.white)
                .frame(width: 156, height: 42)
        }
        .litmusProminentGlassButton()
        .buttonBorderShape(.capsule)
        .tint(AppTheme.accent)
    }
}

// MARK: - Study Deck (Figma "Study Deck")

/// Open this chapter's deck straight away: from the Revise tile on Home, a widget or a reminder.
struct DeckRequest: Equatable {
    let chapter: String
    let subject: String
}

extension EnvironmentValues {
    /// Where a card's diagram grows from when it is opened full screen.
    @Entry var diagramZoom: Namespace.ID?
}

private struct DiagramZoomSource: ViewModifier {
    let id: String
    @Environment(\.diagramZoom) private var namespace
    func body(content: Content) -> some View {
        if let namespace {
            content.matchedTransitionSource(id: id, in: namespace) { $0.clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)) }
        } else {
            content
        }
    }
}

/// Tells an open deck that it is on its way out. The deck is a pushed screen, which is no longer updated from here once its
/// item is cleared, so it watches this instead.
@Observable final class DeckClosing {
    var isClosing = false
}

struct FlashcardsView: View {
    @State private var closing = DeckClosing()
    @Namespace private var zoomNamespace
    let grade: String
    @Binding var request: DeckRequest?
    @State private var subject = "Science"
    @ObservedObject private var catalog = CurriculumCatalog.shared
    @State private var chapters: [DeckChapter] = []
    /// The subject `chapters` belongs to. The page follows it and not the picker, so the layout and the covers change together
    @State private var shownSubject = "Science"
    /// The topic whose chapter the page has already scrolled to
    @State private var scrolledTopic: String?
    @State private var selected: DeckChapter?
    @State private var highlighted: String?
    /// The Home topic whose subject has already been shown, so coming back from a deck keeps the subject picked here
    @State private var shownTopic: String?
    let coins: Int
    /// The topic chosen on Home: its subject and chapter are shown first and ringed in orange.
    var topic: NCERTTopic? = nil
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.appReduceMotion) private var reduceMotion
    private var isRegular: Bool { sizeClass == .regular }
    /// A phone on its side is short but wide (compact height)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isLandscapePhone: Bool { !isRegular && verticalSizeClass == .compact }
    /// Four tiles to a row on iPad and on a phone held sideways, where the width allows it; two on a phone upright,
    /// so a screen shows four decks at once and the list is short
    private var deckColumns: [GridItem] {
        isRegular || isLandscapePhone ? Array(repeating: GridItem(.flexible(), spacing: isRegular ? 18 : 14), count: 4)
                  : [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
    }
    private var tileCorner: CGFloat { 22 }
    /// The window's width, the same one Home uses, so the pickers here match Home's in size and turn with the screen
    @Environment(\.litmusCanvasWidth) private var canvasWidth
    private var screenWidth: CGFloat { canvasWidth ?? 1194 }

    /// A design width scaled the way Home scales it (820-point portrait frame, 1312-point landscape
    /// frame), never wider than the screen minus the side margins.
    private func pickerWidth(_ figma: CGFloat) -> CGFloat {
        let scaled = figma * screenWidth / (screenWidth < 1100 ? 820 : 1312)
        // Never so narrow that "Social Science" is cut off, as it was on a phone
        return min(max(scaled, 280), max(0, screenWidth - 40))
    }

    var body: some View {
        // One scrolling page: the title is the navigation bar's large title ("Study Deck", set where the tab's bar is configured
        // in MainTabView), which collapses into the bar as the tiles scroll, so the header no longer holds screen space
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    // Holds the space above the heading
                    Color.clear
                        .frame(height: 0)
                    // The title is the page's own large heading: it scrolls away with the tiles, so no second, small title is
                    // left sitting under the tab bar
                    Text("Study Deck")
                        .font(.largeTitle.bold())
                        .foregroundStyle(.white)
                        .accessibilityAddTraits(.isHeader)
                    // On the right, at the same scaled widths as Home's pickers (330 and 480 design points)
                    Picker("Subject", selection: $subject) {
                        Text("Science").tag("Science")
                        Text("Social Science").tag("Social Science")
                    }
                    .pickerStyle(.segmented)
                    .frame(width: pickerWidth(330))
                    .frame(maxWidth: .infinity, alignment: .trailing)

                    // Social Science is several books: their decks are listed under a heading for each, as Finder's
                    // "Group By" lists files. Science is one grid.
                    VStack(alignment: .leading, spacing: 28) {
                        if shownSubject == "Social Science" {
                            ForEach(groups) { group in
                                VStack(alignment: .leading, spacing: 12) {
                                    groupHeading(group.title, count: group.chapters.count)
                                    deckGrid(group.chapters)
                                }
                            }
                        } else {
                            deckGrid(chapters)
                        }
                    }
                    .padding(.vertical, 8)
                    .coachTarget(.decks, cornerRadius: tileCorner)

                    if chapters.isEmpty {
                        Text("No flashcards for this subject in \(grade) yet.")
                            .scaledFont(size: 20)
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(maxWidth: .infinity, minHeight: 200)
                    }
                }
                // The large title's own side margin, so the title, the pickers and the tiles share one left edge (and one right)
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .onChange(of: chapters) { _, loaded in
                openRequestedDeck()
                guard let topic, let match = loaded.first(where: { $0.title == topic.chapter }) else { return }
                highlighted = match.id
                // Once for each topic: switching the subject and back leaves the page where it is
                guard scrolledTopic != topic.id else { return }
                scrolledTopic = topic.id
                proxy.scrollTo(match.id, anchor: .center)
            }
        }
        .background { AppBackground() }
        // With the topic cleared, no tile stays ringed for it, and choosing the same one again counts as new
        .onChange(of: topic?.id) { _, id in
            if id == nil { highlighted = nil; shownTopic = nil; scrolledTopic = nil }
        }
        // Said here and not by the deck: the closing deck is only removed once its zoom has ended, and the tab bar would wait
        // for that and then pop in on its own
        .preference(key: HidesTabBarKey.self, value: selected != nil)
        .onReceive(NotificationCenter.default.publisher(for: .litmusCoachCloseScreens)) { _ in selected = nil }
        .navigationDestination(item: $selected) { chapter in
            DeckView(chapter: chapter, coins: coins, closing: closing)
                .minimalBackButton()
                // The tile you tapped grows into the deck, and shrinks back into place on return
                .zoomsOpen(from: chapter.id, in: zoomNamespace)
        }
        .onAppear {
            // `onAppear` runs again on every return from a deck: follow the Home topic only when it is a new one
            guard let topic, topic.id != shownTopic else { return }
            shownTopic = topic.id
            if let wanted = ["Science", "Social Science"].first(where: { $0 == topic.subject }), subject != wanted { subject = wanted }
        }
        // In the same update as the picker, with no animation of its own: loaded a moment later and sprung into place, the covers
        // of one subject slid about in the other's layout
        .onChange(of: "\(subject)|\(catalog.isLoaded)|\(grade)", initial: true) { showChapters() }
        .onChange(of: request) { _, _ in openRequestedDeck() }
        .onChange(of: selected) { old, deck in
            // Only for the zoom: with Reduce Motion the whole screen slides away, and clearing it would leave a black strip
            closing.isClosing = deck == nil && !reduceMotion
            if deck != nil { CoachDemo.send(.deckOpened) }
            else if old != nil { CoachDemo.send(.deckClosed) }
        }
        .onAppear { openRequestedDeck() }
    }

    private func showChapters() {
        guard catalog.isLoaded else { return }
        let loaded = FlashcardLibrary.chapters(subject: subject, grade: grade)
        guard shownSubject != subject || chapters != loaded else { return }
        withTransaction(\.disablesAnimations, true) {
            shownSubject = subject
            chapters = loaded
        }
    }

    /// Goes inside the requested chapter's deck, switching subject first when it is in the other one.
    private func openRequestedDeck() {
        guard let request else { return }
        if subject != request.subject { subject = request.subject; return }
        if let match = chapters.first(where: { $0.title == request.chapter }) {
            self.request = nil
            selected = match
        }
    }

    private struct DeckGroup: Identifiable {
        let title: String
        let chapters: [DeckChapter]
        var id: String { title }
    }

    /// Classes 7 to 9 are grouped by the two parts of their book, Classes 6 and 10 by subject (Class 10 has a book for
    /// each, named beside it). A chapter that belongs to none is kept under "Other", so no deck is ever left out.
    private var groups: [DeckGroup] {
        let named: [DeckGroup] = SocialPart.isUsed(in: grade)
            ? SocialPart.allCases.map { part in
                DeckGroup(title: [part.rawValue, part.bookTitle(grade: grade)].compactMap { $0 }.joined(separator: " – "),
                          chapters: chapters.filter { FlashcardLibrary.isInPart($0.title, part: part) })
            }
            : SocialBranch.allCases.map { branch in
                DeckGroup(title: [branch.rawValue, branch.bookTitle(grade: grade)].compactMap { $0 }.joined(separator: " – "),
                          chapters: chapters.filter { FlashcardLibrary.branch(of: $0.title, grade: grade) == branch })
            }
        let placed = Set(named.flatMap { $0.chapters.map(\.id) })
        let rest = chapters.filter { !placed.contains($0.id) }
        return (named + [DeckGroup(title: "Other", chapters: rest)]).filter { !$0.chapters.isEmpty }
    }

    private func groupHeading(_ title: String, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .scaledFont(size: 20, weight: .semibold)
                .foregroundStyle(.white)
            Rectangle().fill(Color.white.opacity(0.18)).frame(height: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(count) \(count == 1 ? "chapter" : "chapters")")
        .accessibilityAddTraits(.isHeader)
    }

    private func deckGrid(_ decks: [DeckChapter]) -> some View {
        LazyVGrid(columns: deckColumns, spacing: isRegular ? 18 : 14) {
            ForEach(decks) { chapter in
                chapterCard(chapter).id(chapter.id)
            }
        }
    }

    private func chapterCard(_ chapter: DeckChapter) -> some View {
        let reduce = reduceMotion
        return Button {
            highlighted = chapter.id
            selected = chapter
        } label: {
            // A square banner. The picture is an overlay, so its own size never decides the size of the card, and the
            // cover fills the banner edge to edge.
            RoundedRectangle(cornerRadius: tileCorner, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 250/255, green: 240/255, blue: 225/255), Color(red: 232/255, green: 240/255, blue: 252/255)],
                                     startPoint: .top, endPoint: .bottom))
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    ZStack(alignment: .top) {
                        if chapter.coverHasTitle, let cover = chapter.coverImage {
                            Color.clear.overlay { ChapterCoverFill(name: cover) }
                                .accessibilityHidden(true)
                        } else if let cover = chapter.coverImage {
                            Image(cover)
                                .resizable()
                                .scaledToFit()
                                .padding(.top, 46)
                                .padding(.bottom, 8)
                                .padding(.horizontal, 10)
                                .accessibilityHidden(true)
                        } else {
                            Image(systemName: "book.closed.fill")
                                .font(.system(size: 36))
                                .foregroundStyle(Color(red: 0.2, green: 0.35, blue: 0.7).opacity(0.5))
                                .frame(maxHeight: .infinity)
                                .padding(.top, 32)
                                .accessibilityHidden(true)
                        }
                        if !chapter.coverHasTitle {
                            Text(chapter.title)
                                .scaledFont(size: 15, weight: .bold)
                                .foregroundStyle(Color.black.opacity(0.85))
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.7)
                                .padding(.top, 10)
                                .padding(.horizontal, 8)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: tileCorner, style: .continuous))
                // The cover alone is what lifts and grows. Its shadow stays outside: taken along, it showed as a grey block
                // around the cover in the middle of the zoom
                .matchedTransitionSource(id: chapter.id, in: zoomNamespace) {
                    $0.clipShape(RoundedRectangle(cornerRadius: tileCorner, style: .continuous))
                }
                .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
        }
        .buttonStyle(.cardPressSpring)
        .scrollTransition(.interactive, axis: .vertical) { content, phase in
            content
                .opacity(reduce || phase.isIdentity ? 1 : 0.55)
                .scaleEffect(reduce || phase.isIdentity ? 1 : 0.96)
        }
        .accessibilityLabel("\(chapter.title), \(chapter.cards.count) flashcards")
    }
}

// MARK: - Flashcards (Figma "Flashcards")

struct DeckView: View {
    let chapter: DeckChapter
    let coins: Int
    let closing: DeckClosing
    @State private var index = 0
    @State private var screen = CGSize(width: 1210, height: 834)
    private let keyTermsTip = KeyTermsTip()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// The buttons sit a comfortable way in from the corners, not on them
    private let sideInset: CGFloat = 56
    private let topInset: CGFloat = 48

    /// A phone on its side, or the closed Duo, is wide and very short: there the card fills everything under the title
    private var isShort: Bool { screen.width > screen.height && screen.height < 500 }

    /// The card takes the area under the header: about two thirds of the width in landscape (the neighbouring cards peek out
    /// either side) and all the height that is left, with room under it for the reading-speed slider.
    private var cardSize: CGSize {
        let landscape = screen.width > screen.height
        // A phone's card takes nearly the whole width (a sliver of the next card shows at each edge); text is smaller there
        let width = sizeClass == .compact ? screen.width - 44 : min(screen.width * (landscape ? 0.66 : 0.8), 900)
        // What is left once the carousel's own margin (40), the slider's room (56) and the note under it (72) are taken
        var height = min(max(screen.height - 200, 440), 880)
        // A phone's card keeps the proportions of a card (about 5 by 7), not the whole screen's height, so it reads as a flashcard
        if sizeClass == .compact && screen.height > screen.width { height = min(height, (width * (DeviceKind.isDuo ? 1.4 : 1.55)).rounded()) }
        return CGSize(width: width, height: height)
    }

    var body: some View {
        ZStack {
            AppBackground()
                .onGeometryChange(for: CGSize.self) { $0.size } action: { screen = $0 }
            GeometryReader { area in
                // Filling the screen, the card's text comes first: the note and its report link stay on the full-screen card
                let short = isShort
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    DeckCarousel(cards: chapter.cards, index: $index,
                                 size: short ? CGSize(width: area.size.width - 32, height: max(220, area.size.height - 24)) : cardSize,
                                 sliderOnCard: short)
                    Spacer(minLength: 0)
                    if !short {
                        Color.clear.frame(height: 56)   // the reading-speed slider hangs below the card
                        if let card = chapter.cards[safe: index] {
                            FlashcardAccuracyNote(chapter: chapter.title, card: card.title)
                        }
                    }
                }
                .frame(width: area.size.width, height: area.size.height)
            }
            .ignoresSafeArea(.container, edges: isShort ? .bottom : [])
        }
        // Under the title, so the gold words in the card below stay in view while the tip is read
        .overlay(alignment: .top) {
            if !CoachDemo.isRunning {
                Color.clear
                    .frame(width: 1, height: 1)
                    .popoverTip(keyTermsTip, arrowEdge: .top)
            }
        }
        // The system's back button returns to the study deck; the tab bar steps aside while a deck is open
        // In the tour the guide bar has this spot, and a title would only show through it
        // Closing the popup by tapping outside it does not retire the tip, so moving to another card does. Only once it has
        // been offered: one still held back for the day is left to show later
        .onChange(of: index) { _, _ in
            if !CoachDemo.isRunning && keyTermsTip.shouldDisplay { keyTermsTip.invalidate(reason: .actionPerformed) }
        }
        .centeredTitle(CoachDemo.isRunning ? "" : "Flashcards")
        // Going back, the screen clears quickly so that only the chapter's cover flies home. The screen is wider than the square
        // cover, and what was left of it trailed beside the cover as a grey strip
        .opacity(closing.isClosing ? 0 : 1)
        .animation(.easeOut(duration: 0.08), value: closing.isClosing)
        // `AppBackground` already fills the screen; the system's own black backing behind it would stay when the rest fades
        .containerBackground(.clear, for: .navigation)
        // No coin counter here: an open deck is for reading the cards, so the study deck's own coin badge is not repeated over it
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}


/// The card's text, split into sentences so the reading can be followed: the one being spoken is kept in the middle of the
/// card, scrolling by itself as the narration moves on, and the word being said is lit.
struct NarratedText: View {
    let text: String
    let keywords: [String]
    let spokenRange: NSRange?
    /// 25 on the deck card; larger on the full-screen card
    var fontSize: CGFloat = 25
    /// A diagram shown above the text, inside the same scroll, so the picture and the words move together
    var imageName: String?
    var imageMaxHeight: CGFloat = 160
    var imageLabel: String = ""
    /// Printed under the diagram: its figure number and caption
    var figureCaption: String?
    var onZoom: (() -> Void)?
    /// False on the cards beside the front one: same layout, but nothing to scroll or tap
    var scrolls = true
    /// The card's title, when the accuracy note and its report link follow the text, at the end of the scroll
    var noteFor: String?
    @Environment(\.appReduceMotion) private var reduceMotion
    /// The bottom of the text fades out over this share of its height
    private static let fade = 0.08
    @State private var height: CGFloat = 0

    private struct Sentence: Identifiable {
        let id: Int
        let text: String
        let location: Int     // UTF-16 offset in the whole text
        var length: Int { text.utf16.count }
    }

    /// Split once, when the card's text is first shown, not on every redraw.
    private let sentences: [Sentence]

    init(text: String, keywords: [String], spokenRange: NSRange?, fontSize: CGFloat = 25,
         imageName: String? = nil, imageMaxHeight: CGFloat = 160, imageLabel: String = "", figureCaption: String? = nil, onZoom: (() -> Void)? = nil,
         scrolls: Bool = true, noteFor: String? = nil) {
        self.scrolls = scrolls
        self.noteFor = noteFor
        self.fontSize = fontSize
        self.figureCaption = figureCaption
        self.imageName = imageName
        self.imageMaxHeight = imageMaxHeight
        self.imageLabel = imageLabel
        self.onZoom = onZoom
        self.text = text
        self.keywords = keywords
        self.spokenRange = spokenRange
        var result: [Sentence] = []
        var current = ""
        var start = 0
        var offset = 0
        for position in text.indices {
            let character = text[position]
            let width = String(character).utf16.count
            // Space or a line break between two sentences belongs to neither: it would indent the next one
            if current.isEmpty && character.isWhitespace {
                offset += width
                start = offset
                continue
            }
            current.append(character)
            offset += width
            if character == "\n" || (".!?".contains(character) && Self.endsSentence(text, at: position)) {
                result.append(Sentence(id: result.count, text: current, location: start))
                current = ""
                start = offset
            }
        }
        if !current.isEmpty { result.append(Sentence(id: result.count, text: current, location: start)) }
        sentences = result
    }

    /// Abbreviations and dotted initials that are followed by a capital or a number without ending the sentence.
    private static let abbreviations: Set<String> = ["Dr", "Mr", "Mrs", "St", "Prof", "Fig", "No", "vs", "approx", "e.g", "i.e"]

    /// A full stop ends a sentence only when the text ends there or a new sentence follows: not in "1.676 m", "i.e. the",
    /// "etc.), a bigger area", "Fig. 3" or initials such as "B.R. Ambedkar".
    private static func endsSentence(_ text: String, at position: String.Index) -> Bool {
        let rest = text[text.index(after: position)...]
        guard let next = rest.first else { return true }
        guard next.isWhitespace else { return false }
        if let following = rest.first(where: { !$0.isWhitespace }), following.isLowercase { return false }
        let word = String(text[..<position].reversed().prefix { $0.isLetter || $0 == "." }.reversed())
        let initials = word.contains(".") && word.split(separator: ".").allSatisfy { $0.count == 1 && $0.first?.isUppercase == true }
        return !initials && !abbreviations.contains(word)
    }

    private func index(of range: NSRange?) -> Int? {
        guard let range else { return nil }
        return sentences.last(where: { $0.location <= range.location })?.id
    }

    var body: some View {
        let parts = sentences
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 6) {
                    if let imageName {
                        HStack(spacing: 0) {
                            Spacer(minLength: 0)
                            diagram(imageName)
                            Spacer(minLength: 0)
                        }
                        .padding(.top, 14)
                        .padding(.bottom, 18)
                    }
                    ForEach(parts) { sentence in
                        Text(KeywordHighlighter.attributed(sentence.text, keywords: keywords, spokenRange: relativeRange(in: sentence)))
                            .scaledFont(size: fontSize, weight: .regular)
                            .foregroundStyle(.white.opacity(0.97))
                            .lineSpacing(fontSize * 0.28)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(sentence.id)
                    }
                    if let noteFor {
                        FlashcardAccuracyNote(card: noteFor).frame(maxWidth: .infinity).padding(.top, 28)
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 30)
                // Scrolled to the end, the last line stands clear of the fade
                .padding(.bottom, max(8, height * Self.fade))
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDisabled(!scrolls)
            .allowsHitTesting(scrolls)
            .onChange(of: index(of: spokenRange)) { _, sentence in
                guard let sentence else { return }
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.6)) { proxy.scrollTo(sentence, anchor: .center) }
            }
        }
        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 1 - Self.fade), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
        .frame(maxHeight: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
    }

    private func diagram(_ name: String) -> some View {
        VStack(spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                Image(name)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: imageMaxHeight)
                    .padding(6)
                    .background(ConceptDiagrams.backdrop(for: name), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    // Only the front card's picture can be opened, and a neighbour may show the same one
                    .modifier(DiagramZoomSource(id: onZoom == nil ? "waiting \(name)" : name))
                    .accessibilityLabel(imageLabel)
                if let onZoom {
                    Button(action: onZoom) {
                        Image(systemName: "plus.magnifyingglass")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Color.black.opacity(0.7), in: Circle())
                    }
                    .accessibilityLabel("Zoom into the diagram")
                    .offset(x: 10, y: 10)
                }
            }
            .onTapGesture { onZoom?() }
            if let figureCaption, !figureCaption.isEmpty {
                Text(figureCaption)
                    .scaledFont(size: 15, weight: .semibold)
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
            }
        }
    }

    /// The spoken word, relative to one sentence; nil when it is in another.
    private func relativeRange(in sentence: Sentence) -> NSRange? {
        guard let spokenRange, spokenRange.location >= sentence.location, spokenRange.location < sentence.location + sentence.length else { return nil }
        let length = min(spokenRange.length, sentence.location + sentence.length - spokenRange.location)
        return NSRange(location: spokenRange.location - sentence.location, length: length)
    }
}


/// One card shown across the whole screen, for reading from further away: a larger title and text, the diagram when the
/// card has one, and the same Close button as the other full-screen pages.
struct CardFullScreenView: View {
    let card: FlashcardCard
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appReduceMotion) private var reduceMotion
    @StateObject private var narrator = CardNarrator()
    @State private var showsRate = false
    @State private var zoomedImage: ZoomImage?
    @Namespace private var diagramNamespace
    @AppStorage(CardNarrator.rateKey) private var speechRate = Double(AVSpeechUtteranceDefaultSpeechRate)

    private var reading: Bool { narrator.narratingCardID == card.id }
    private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// A phone on its side has little height: smaller margins and picture, so the text shows without scrolling
    private var isSideways: Bool { verticalSizeClass == .compact }

    /// The word being read, relative to the card's text (the narration starts with the title).
    private var bodySpokenRange: NSRange? {
        guard reading, let range = narrator.spokenRange else { return nil }
        let offset = (card.title + ". ").utf16.count
        guard range.location >= offset else { return nil }
        return NSRange(location: range.location - offset, length: range.length)
    }

    /// Same control as under the deck card: tortoise to hare, shown once the speaker has been tapped.
    private var rateControl: some View {
        HStack(spacing: 12) {
            Text("Reading speed").scaledFont(size: 17, weight: .semibold).foregroundStyle(.white).fixedSize()
            Image(systemName: "tortoise.fill").foregroundStyle(.white.opacity(0.8))
            Slider(value: $speechRate, in: Double(CardNarrator.rateRange.lowerBound)...Double(CardNarrator.rateRange.upperBound)) { editing in
                if !editing { narrator.rateChanged() }
            }
            .tint(AppTheme.accent)
            Image(systemName: "hare.fill").foregroundStyle(.white.opacity(0.8))
        }
        .font(.system(size: 19))
        .padding(.horizontal, 20).padding(.vertical, 12)
        .frame(maxWidth: 440)
        .litmusGlass(in: Capsule())
        .padding(.horizontal, 16)
        .padding(.bottom, 24)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Reading speed")
    }

    private func cornerButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: symbol).labelStyle(.iconOnly)
                .contentTransition(.symbolEffect(.replace))
                .font(.system(size: 17, weight: .semibold)).frame(width: 40, height: 40)
        }
        .litmusGlassButton().buttonBorderShape(.circle).tint(.white)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                // The same backdrop as the deck behind it, edge to edge, so the zoom lands on an identical scene
                AppBackground().ignoresSafeArea()
                // Dimmed to the same dark scene as the deck behind it
                Color.black.opacity(0.55).ignoresSafeArea()
                // The same highlighted keywords and read-along as on the deck card, set larger; the diagram scrolls with it, and so
                // does the accuracy note, after the last line: the card itself has the whole screen
                NarratedText(text: card.body, keywords: card.keywords, spokenRange: bodySpokenRange, fontSize: isPhone ? 20 : 34,
                             imageName: card.imageName, imageMaxHeight: isSideways ? 150 : isPhone ? 240 : 300,
                             imageLabel: ConceptDiagrams.accessibilityLabel(for: card.imageName, title: card.title), figureCaption: card.figureCaption,
                             onZoom: card.imageName == nil ? nil : { zoomedImage = ZoomImage(name: card.imageName ?? "", title: card.title) },
                             noteFor: card.title)
                .frame(maxWidth: 900)
                // An iPhone is narrow: smaller margins, so the text runs the width of the screen at about the system's text size
                .padding(.horizontal, isPhone ? 8 : 48)
                .padding(.top, isSideways ? 72 : isPhone ? 96 : 88)
                // While the speed slider is up, the text makes room for it rather than running underneath
                .padding(.bottom, showsRate ? 92 : isSideways ? 0 : 24)
                .frame(maxWidth: .infinity)
            }
            // The slider is glass and floats over the text
            .overlay(alignment: .bottom) {
                if showsRate { rateControl.transition(.move(edge: .bottom).combined(with: .opacity)) }
            }
            // Buttons sit inside the corners, clear of the bezel, and the zoom never carries them past the display edge
            .overlay(alignment: .top) {
                ZStack {
                    // A phone has little room between the two buttons, so a long title runs to more lines, shown whole
                    Text(card.title).font(isPhone ? .subheadline.weight(.semibold) : .headline).foregroundStyle(.white)
                        .multilineTextAlignment(.center).lineLimit(isPhone ? 3 : 1)
                        .fixedSize(horizontal: false, vertical: isPhone)
                        .padding(.horizontal, isPhone ? 68 : 96)
                    HStack {
                        cornerButton(symbol: "arrow.down.right.and.arrow.up.left", label: "Exit full screen") { narrator.stop(); dismiss() }
                        Spacer()
                        cornerButton(symbol: reading ? "speaker.wave.2.fill" : "speaker.wave.2", label: reading ? "Stop reading this card" : "Read this card aloud") {
                            narrator.toggle(cardID: card.id, title: card.title, body: card.body)
                            withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.3)) { showsRate = narrator.narratingCardID == card.id }
                        }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, isSideways ? 12 : 28)
            }
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
        .environment(\.diagramZoom, diagramNamespace)
        .fullScreenCover(item: $zoomedImage) {
            ImageZoomView(image: $0).zoomsOpen(from: $0.id, in: diagramNamespace)
        }
        .onDisappear { narrator.stop() }
        .hidesStatusBarOnPad()
        .preferredColorScheme(.dark)
    }
}
