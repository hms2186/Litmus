//
//  Compat.swift
//  Litmus
//
//  Liquid Glass helpers that also follow Reduce Transparency and Increase Contrast.
//
//  Use these instead of calling `glassEffect` or `.buttonStyle(.glass)` directly: those skip these settings and the
//  app's tints. This file is in Shared/ because both the app and the widget extension draw glass.
//
//  The helpers carry a `litmus` prefix so they are not mistaken for Apple's own APIs.
//

import SwiftUI
import UIKit

private func makeGlass(clear: Bool, tint: Color?, interactive: Bool) -> Glass {
    var glass: Glass = clear ? .clear : .regular
    if let tint { glass = glass.tint(tint) }
    if interactive { glass = glass.interactive() }
    return glass
}

extension View {
    /// Liquid Glass.
    /// `interactive` is for controls that respond to touch. `clear` is the more transparent variant.
    /// Follows the device's Reduce Transparency (an opaque fill) and Increase Contrast (a clear outline); the default look is unchanged.
    func litmusGlass<S: Shape>(interactive: Bool = false, clear: Bool = false, tint: Color? = nil, in shape: S) -> some View {
        modifier(AdaptiveGlass(interactive: interactive, clear: clear, tint: tint, shape: shape))
    }

    /// Glass drawn as its own layer behind the content, instead of wrapping it. Use it for a glass shelf that holds tiles
    /// with a zoom transition: a glass effect that wraps its content is rendered together with it, so the whole
    /// shelf zoomed with the tile and its glass came back late. As a separate background the tiles are left to the transition.
    func litmusGlassBackdrop<S: Shape>(clear: Bool = false, in shape: S) -> some View {
        background { Color.clear.litmusGlass(clear: clear, in: shape) }
    }

    /// The glass button style (it draws its own pointer hover).
    func litmusGlassButton() -> some View {
        // White labels: the app's blue accent stays for prominent buttons and selection, not for button text
        buttonStyle(.glass).tint(.white)
    }

    /// The prominent glass button style, filled with the accent (the app-wide tint is white).
    func litmusProminentGlassButton() -> some View {
        buttonStyle(.glassProminent).tint(Color(red: 10/255, green: 132/255, blue: 255/255))
    }

    /// The system's soft scroll edge effect.
    func litmusSoftScrollEdge(for edges: Edge.Set) -> some View {
        scrollEdgeEffectStyle(.soft, for: edges)
    }

    /// Puts `content` in a top safe-area bar when `enabled`: the page insets below it and the system's scroll edge
    /// effect fades scrolling content under it. Does nothing otherwise.
    @ViewBuilder
    func litmusTopControlsBar<Bar: View>(enabled: Bool, @ViewBuilder content: () -> Bar) -> some View {
        if enabled {
            self.safeAreaBar(edge: .top, spacing: 0) { content() }
        } else {
            self
        }
    }

    /// A clear bar along the bottom edge with the soft scroll edge, when `enabled`. An iPhone turned sideways has
    /// no bottom safe area to speak of, so nothing fades the page where the floating tab bar sits; this gives the page that edge.
    @ViewBuilder
    func litmusBottomFadeBar(enabled: Bool, height: CGFloat) -> some View {
        if enabled {
            self.safeAreaBar(edge: .bottom, spacing: 0) { Color.clear.frame(height: height) }
                .scrollEdgeEffectStyle(.soft, for: .bottom)
        } else {
            self
        }
    }

    /// The soft scroll edge under the bar.
    func litmusSoftTopEdge() -> some View {
        scrollEdgeEffectStyle(.soft, for: .top)
    }

    /// The glass button style with the label in red, for a destructive action (a destructive-role button in glass).
    func litmusDestructiveGlassButton() -> some View {
        buttonStyle(.glass).tint(.red)
    }

    /// Chooses between the glass and the prominent glass button style, for a button that is the chosen one only some of the time.
    @ViewBuilder
    func litmusGlassStyle(prominent: Bool) -> some View {
        if prominent { litmusProminentGlassButton() } else { litmusGlassButton() }
    }
}


extension View {
    /// A pushed screen's title, native: the bar's inline title, centred, with the back button showing only its chevron.
    func centeredTitle(_ title: String) -> some View {
        self
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }

    /// A pushed screen whose content scrolls: the large title at the left under the bar, which collapses into the centred
    /// inline title as the content scrolls.
    func largeTitle(_ title: String) -> some View {
        self
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.large)
    }

    /// A pushed screen that sets its own title elsewhere: the system's back button, untouched.
    func minimalBackButton() -> some View { self }
}


private struct AdaptiveGlass<S: Shape>: ViewModifier {
    let interactive: Bool
    let clear: Bool
    let tint: Color?
    let shape: S
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(Color(white: 0.17), in: shape)
                .background(tint ?? .clear, in: shape)
                .overlay(shape.stroke(Color.white.opacity(contrast == .increased ? 0.7 : 0.25), lineWidth: contrast == .increased ? 1.5 : 1))
        } else if contrast == .increased {
            glass(content).overlay(shape.stroke(Color.white.opacity(0.7), lineWidth: 1.5))
        } else {
            glass(content)
        }
    }

    private func glass(_ content: Content) -> some View {
        content.glassEffect(makeGlass(clear: clear, tint: tint, interactive: interactive), in: shape)
    }
}
