//
//  LitmusSplashView.swift
//  The launch animation: on the deep red-to-black backdrop LITMUS comes into focus at the centre of the screen,
//  the tagline unspools beneath it, and the whole scene zooms and fades to show the dashboard underneath.
//
//  Storyboard (about 2 s):
//   1  The dashboard is built behind the still backdrop, so nothing animates while the main thread is busy.
//   2  The light warms the room and LITMUS fades in and settles.
//   3  A filament runs out from the word and the tagline fades in: Focus. Explain. Revise.
//   4  After a moment to read it, the scene fades into the dashboard.
//  With Reduce Motion on, it is a short fade.
//

import SwiftUI

struct LitmusSplashView: View {
    /// The name and tagline are showing: the dashboard can be built now, while the scene holds.
    var onHold: () -> Void = {}
    /// The dashboard has been built and is on screen underneath.
    @Binding var dashboardReady: Bool
    var onFinished: () -> Void

    @Environment(\.appReduceMotion) private var reduceMotion

    @State private var backdropIn = true
    @State private var locked = false
    @State private var titleIn = false
        @State private var filament = false
    @State private var taglineIn = false
    @State private var leaving = false
    /// Scales the lock-up down on narrow windows (Split View, Slide Over) so the name is never cut off
    @State private var fit: CGFloat = 1

    private let letters = Array("LITMUS")
    private let words = ["Focus", "Explain", "Revise"]

    private let amber = Color(red: 255/255, green: 200/255, blue: 61/255)
    private let ember = Color(red: 255/255, green: 82/255, blue: 40/255)

    var body: some View {
        ZStack {
            background

            VStack(spacing: 22) {
                title
                tagline
            }
            .scaleEffect(fit)
            // Dissolve the lock-up into the crimson backdrop before the backdrop itself clears onto Home, so "LITMUS" never
            // ghosts over Home cards and never triggers offscreen compositing artifacts.
            .scaleEffect(leaving ? 1.04 : 1)
            .opacity(leaving ? 0 : 1)
            .animation(.easeOut(duration: 0.16), value: leaving)
        }
        // The lock-up is pinned to the middle of the full screen from the first frame
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .ignoresSafeArea()
        .onGeometryChange(for: CGFloat.self) { min(1, $0.size.width / 700) } action: { fit = $0 }
        .haptic(.impact(weight: .light), trigger: locked)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Litmus. Focus. Explain. Revise.")
        .task { await play() }
    }

    // MARK: - Layers

    /// Deep red falling to black; the light warms it as the name appears.
    private var background: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.36, green: 0.03, blue: 0.06), Color(red: 0.04, green: 0.0, blue: 0.01), .black],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [ember.opacity(0.30), Color(red: 0.5, green: 0.05, blue: 0.05).opacity(0.14), .clear],
                           center: UnitPoint(x: 0.5, y: 0.5), startRadius: 0, endRadius: 760)
                .opacity(locked ? 1 : 0)
                .animation(.easeOut(duration: 0.8), value: locked)
        }
        // Solid from the first frame, so the dashboard never shows through; it comes up out of black
        .overlay(Color.black.opacity(backdropIn ? 0 : 1))
        .opacity(leaving ? 0 : 1)
        .animation(.easeInOut(duration: 0.32), value: leaving)
    }

    /// The name fades in and settles from a touch smaller. No blur: a blurred layer is soft while it animates and
    /// redrawn every frame, which made the old reveal look hazy and stutter. The glow is fixed, only its opacity moves.
    private var title: some View {
        Text("LITMUS")
            .font(.system(size: 92, weight: .heavy).width(.expanded))
            .tracking(8)
            // Tracking adds space after the last letter; balance it so the name is optically centred
            .padding(.leading, 8)
            .foregroundStyle(LinearGradient(colors: [.white, Color(red: 1, green: 0.88, blue: 0.7)], startPoint: .top, endPoint: .bottom))
            .fixedSize()
            .shadow(color: ember.opacity(0.45), radius: 24)
            .scaleEffect(titleIn ? 1 : 0.94)
            .opacity(titleIn ? 1 : 0)
            .animation(.easeOut(duration: 0.5), value: titleIn)
    }

    /// A thin filament runs out from the word, and the tagline fades in along it, word by word.
    private var tagline: some View {
        ZStack {
            Capsule()
                .fill(LinearGradient(colors: [.clear, amber, .clear], startPoint: .leading, endPoint: .trailing))
                .frame(width: 420, height: 2)
                .scaleEffect(x: filament ? 1 : 0.02, anchor: .center)
                .opacity(filament ? (taglineIn ? 0.35 : 1) : 0)
                .offset(y: -26)

            HStack(spacing: 16) {
                ForEach(words.indices, id: \.self) { index in
                    Text(words[index])
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                        .tracking(2)
                        .opacity(taglineIn ? 1 : 0)
                        .offset(y: taglineIn ? 0 : 8)
                        .animation(.easeOut(duration: 0.35).delay(Double(index) * 0.08), value: taglineIn)
                }
            }
        }
        .frame(height: 44)
    }

    // MARK: - The sequence

    private func play() async {
        if reduceMotion {
            withAnimation(.easeIn(duration: 0.3)) { backdropIn = true; locked = true; titleIn = true; taglineIn = true; filament = true }
            try? await Task.sleep(for: .seconds(0.45))
            guard !Task.isCancelled else { return }
            onHold()
            let waitStart = Date()
            while (!dashboardReady || !CurriculumCatalog.shared.isLoaded) && !Task.isCancelled && Date().timeIntervalSince(waitStart) < 1.8 {
                try? await Task.sleep(for: .milliseconds(40))
            }
            withAnimation(.easeOut(duration: 0.35)) { leaving = true }
            try? await Task.sleep(for: .seconds(0.35))
            onFinished()
            return
        }

        // 1. Reveal LITMUS first on an uncontended main actor + CPU (no dashboard mount or JSON decode yet)
        withAnimation(.easeOut(duration: 0.45)) { backdropIn = true; locked = true; titleIn = true }
        try? await Task.sleep(for: .seconds(0.32))
        guard !Task.isCancelled else { return }

        // 2. Filament and tagline animate while the main thread and CPU remain uncontended
        withAnimation(.easeOut(duration: 0.35)) { filament = true }
        try? await Task.sleep(for: .seconds(0.10))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.35)) { taglineIn = true }
        try? await Task.sleep(for: .seconds(0.42))
        guard !Task.isCancelled else { return }

        // 3. Animations finished: mount MainTabView & decode curriculum at utility priority during the hold
        onHold()
        let waitStart = Date()
        while (!dashboardReady || !CurriculumCatalog.shared.isLoaded) && !Task.isCancelled && Date().timeIntervalSince(waitStart) < 1.8 {
            try? await Task.sleep(for: .milliseconds(30))
        }

        // 4. Fade into the settled dashboard
        withAnimation(.easeInOut(duration: 0.32)) { leaving = true }
        try? await Task.sleep(for: .seconds(0.32))
        onFinished()
    }
}

#Preview {
    LitmusSplashView(dashboardReady: .constant(true)) {}
}
