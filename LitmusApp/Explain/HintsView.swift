//
//  HintsView.swift
//  Prototype
//
//  Exact Implementation of Figma Node 1264:2792 ("feynman Screen 5" - Hints 3D Carousel).
//  Follows Apple HIG for iPadOS 18 with fluid swipeable carousel, neon orange active card highlight,
//  and native capsule actions.
//

import SwiftUI

public struct HintCard: Identifiable, Equatable {
    public let id: Int
    public let title: String
    public let bodyText: String
    public let indexLabel: String
    public let keywords: [String]
    
    public init(id: Int, title: String, bodyText: String, indexLabel: String, keywords: [String] = []) {
        self.id = id
        self.title = title
        self.bodyText = bodyText
        self.indexLabel = indexLabel
        self.keywords = keywords
    }
}

/// Builds the hint cards. The follow-up question, what was missing or vague and what was right are
/// shown on the debrief screen; this page holds only hints: nudge questions for the ideas still needed, and the
/// concept's own hint when there is no such question.
enum HintCardBuilder {
    static func cards(state: AttemptState, concept: CompiledConcept?, decision: Decision?, fallback: [HintCard] = [], keywords: [String] = []) -> [HintCard] {
        guard let concept else { return fallback }
        let open = concept.keyPoints.filter { keyPoint in
            decision?.keyPointOutcomes[keyPoint.id].map { $0 != .pass } ?? false
        }
        // While a required idea is open, the hints are about required ideas: Hint 1 used to be the concept's own hint,
        // which can be about an idea that is not needed to pass
        let required = open.filter { $0.role == .core }
        // The question the review already shows for free
        let asked = decision.flatMap { DebriefComposer.shownQuestion(report: $0.report, outcome: $0.outcome, concept: concept) }
        var hints: [String] = []
        for keyPoint in required.isEmpty ? open : required {
            guard let nudge = keyPoint.followUp, nudge != asked, !hints.contains(nudge) else { continue }
            hints.append(nudge)
        }
        // Only the question already asked is left: better to repeat it than to turn to another idea
        if hints.isEmpty, !required.isEmpty, let asked { hints = [asked] }
        // With every nudge already shown, the concept's own hint is the one thing left that is new
        if hints.isEmpty { hints = [concept.hint] }
        let texts = hints.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let final = texts.isEmpty ? [concept.probe] : texts
        return final.prefix(5).enumerated().map { index, text in
            HintCard(id: index, title: "Hint \(index + 1)", bodyText: OwnWords.shown(text), indexLabel: "\(index + 1)/\(min(final.count, 5))", keywords: keywords)
        }
    }
}

public struct HintsView: View {
    public var coinBalance: Int
    public var hintCards: [HintCard]
    public var onTryAgain: () -> Void
    public var onSessionSummary: () -> Void

    @State private var activeIndex: Int = 0
    /// Taken straight from the window, so a turn of the device is one layout pass, not a second one a moment later
    @Environment(\.litmusCanvasWidth) private var canvasWidth
    private var rootWidth: CGFloat { canvasWidth ?? 1194 }
    @State private var bulbLit = false
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.appReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isPhone: Bool { sizeClass == .compact }
    /// An iPhone on its side, too low for a column
    private var isSideways: Bool { verticalSizeClass == .compact && UIDevice.current.userInterfaceIdiom == .phone && !DeviceKind.isDuo }

    public init(
        hintCards: [HintCard],
        coinBalance: Int = 7,
        onTryAgain: @escaping () -> Void,
        onSessionSummary: @escaping () -> Void
    ) {
        self.hintCards = hintCards
        self.coinBalance = coinBalance
        self.onTryAgain = onTryAgain
        self.onSessionSummary = onSessionSummary
    }

    
    public var body: some View {
        Group {
            if isSideways { sidewaysBody } else if isPhone { phoneBody } else { tabletBody }
        }
        .onAppear { bulbLit = true }
    }

    /// An iPhone: one column the width of the screen, the cards at a reading size, the two choices side by side at the
    /// foot, and the engineer beside the title instead of behind the cards
    private var phoneBody: some View {
        ZStack {
            AppBackground().ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 10) {
                    phoneTitle
                    Spacer(minLength: 0)
                    Image("engineer_hints")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 96)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 20)
                .padding(.top, 64)

                Spacer(minLength: 12)

                phoneCards(width: 340)
                .frame(maxHeight: 420)

                Spacer(minLength: 12)

                HStack(spacing: 12) { phoneButtons }
                .padding(.horizontal, 20)
                .padding(.bottom, 96)
            }
        }
    }

    /// An iPhone on its side: the title and the two choices on the left, the cards taking the height beside them
    private var sidewaysBody: some View {
        ZStack {
            AppBackground().ignoresSafeArea()
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) { phoneTitle }
                    Spacer(minLength: 0)
                    phoneButtons
                }
                .frame(width: 180)
                phoneCards(width: 440)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 12)
        }
    }

    @ViewBuilder
    private var phoneTitle: some View {
        Text("Hints")
            .font(.largeTitle.weight(.bold))
            .foregroundStyle(.white)
        Image(systemName: "lightbulb.fill")
            .font(.system(size: 26, weight: .bold))
            .foregroundStyle(AppTheme.focusGold)
            .shadow(color: AppTheme.focusGold.opacity(0.6), radius: 10)
            .symbolEffect(.bounce, value: bulbLit && !reduceMotion)
    }

    private func phoneCards(width: CGFloat) -> some View {
        GeometryReader { geo in
            DeckCarousel(
                cards: hintCards.map { FlashcardCard(id: "\($0.id)", title: $0.title, body: $0.bodyText, imageName: nil, pitfall: nil, keywords: $0.keywords) },
                index: $activeIndex,
                size: CGSize(width: min(geo.size.width - 64, width), height: min(geo.size.height, 400)),
                showsEnlarge: false
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var phoneButtons: some View {
        Button(action: onTryAgain) {
            Text("Try again")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
        }
        .litmusProminentGlassButton()
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .tint(AppTheme.accent)

        Button(action: onSessionSummary) {
            Text("Summary")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
        }
        .litmusGlassButton()
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .accessibilityLabel("Session Summary")
    }

    private var tabletBody: some View {
        ZStack {
            // For reading, so on the app's own backdrop, as the review and summary screens are
            AppBackground()
                .ignoresSafeArea()
            
            // The engineer points at the cards from the bottom right (Figma "Hints")
            GeometryReader { geo in
                Image("engineer_hints")
                    .resizable()
                    .scaledToFit()
                    .frame(height: geo.size.height * 0.58)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .offset(x: geo.size.width * 0.037)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            // Main Overlay Content: one left column, so the title, cards and buttons share a centre line
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Text("Hints")
                        .scaledFont(size: 52, weight: .bold)
                        .foregroundStyle(Color.white)
                    Image(systemName: "lightbulb.fill")
                        .font(.system(size: 42, weight: .bold))
                        .foregroundStyle(AppTheme.focusGold)
                        .shadow(color: AppTheme.focusGold.opacity(0.6), radius: 14)
                        .symbolEffect(.bounce, value: bulbLit && !reduceMotion)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // The same place as the Topic heading on the other Explain screens
                .padding(.leading, 28)
                // The larger title is centred on the line the Topic heading (34 pt, top 70) sits on
                .padding(.top, 60)

                Spacer(minLength: 20)

                // 3D Horizontal Carousel (Figma 1264:2792)
                carouselCardsView
                    .frame(height: 440)

                Spacer(minLength: 20)

                HStack(spacing: 20) {
                    Button(action: onTryAgain) {
                        Text("Try again")
                            .scaledFont(size: 17, weight: .semibold)
                            .frame(width: 170, height: 48)
                    }
                    .litmusProminentGlassButton()
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .tint(AppTheme.accent)

                    Button(action: onSessionSummary) {
                        Text("Session Summary")
                            .scaledFont(size: 17, weight: .semibold)
                            .foregroundStyle(.white)
                            .frame(width: 170, height: 48)
                    }
                    .litmusGlassButton()
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                }
                .padding(.bottom, 64)
            }
            .frame(width: rootWidth * 0.66)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    
    // MARK: - Carousel Cards View
    private var carouselCardsView: some View {
        DeckCarousel(
            cards: hintCards.map { FlashcardCard(id: "\($0.id)", title: $0.title, body: $0.bodyText, imageName: nil, pitfall: nil, keywords: $0.keywords) },
            index: $activeIndex,
            size: CGSize(width: 450, height: 380),
            showsEnlarge: false
        )
    }
}
