//
//  WindowLayout.swift
//  Layout that stays calm while the window changes size.
//
//  When the sidebar opens or closes, the system animates the width of the content frame by frame. A layout that
//  reads that width into state would be rebuilt on every one of those frames. `onSettledWidth` reports the width
//  once it has stopped changing, so a screen switches layout once, and eases into it, instead of fighting the
//  system's own motion.
//

import SwiftUI

private struct SettledWidth: ViewModifier {
    let delay: Duration
    let action: (CGFloat) -> Void

    @State private var width: CGFloat = 0
    @State private var reported = false

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width.rounded() } action: { width = $0 }
            .task(id: width) {
                guard width > 0 else { return }
                // The first width is reported at once; later ones when the size has held still
                if reported {
                    try? await Task.sleep(for: delay)
                    guard !Task.isCancelled else { return }
                }
                reported = true
                action(width)
            }
    }
}

extension View {
    /// Calls `action` with this view's width when it first appears, then each time it settles after a change.
    func onSettledWidth(delay: Duration = .milliseconds(140), perform action: @escaping (CGFloat) -> Void) -> some View {
        modifier(SettledWidth(delay: delay, action: action))
    }
}

// MARK: - One design, every iPad
//
// The app is drawn for the 11-inch iPad (1194 x 834 pt, landscape). On the 13-inch iPad Pro and the iPad mini the same
// drawing is laid out in a proportionally scaled window and shown at that scale, so every size, gap and line of text
// keeps its proportion and nothing is redrawn or moved. The extra (or missing) room is only the difference in aspect ratio.

private struct LitmusCanvasWidthKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

extension EnvironmentValues {
    var litmusCanvasWidth: CGFloat? {
        get { self[LitmusCanvasWidthKey.self] }
        set { self[LitmusCanvasWidthKey.self] = newValue }
    }
}

private struct LitmusScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

extension EnvironmentValues {
    /// How much the drawing is magnified on screen (1 when unscaled). Window-space frames and keyboard heights are
    /// divided by this to get layout units inside the scaled canvas.
    var litmusScale: CGFloat {
        get { self[LitmusScaleKey.self] }
        set { self[LitmusScaleKey.self] = newValue }
    }
}

private struct DesignScaled: ViewModifier {
    /// The 11-inch iPad the screens are drawn for
    static let landscape = CGSize(width: 1194, height: 834)
    /// Within this much of the 11-inch size nothing is scaled
    static let tolerance: CGFloat = 0.04
    /// A small or split window shrinks the drawing only so far; below this the layouts adapt on their own
    static let limits: ClosedRange<CGFloat> = 0.85...1.25

    func body(content: Content) -> some View {
        GeometryReader { geo in
            let insets = geo.safeAreaInsets
            let full = CGSize(width: geo.size.width + insets.leading + insets.trailing,
                              height: geo.size.height + insets.top + insets.bottom)
            let reference = full.width >= full.height ? Self.landscape : CGSize(width: Self.landscape.height, height: Self.landscape.width)
            let raw = min(full.width / reference.width, full.height / reference.height)
            let scale = abs(raw - 1) <= Self.tolerance ? 1 : min(max(raw, Self.limits.lowerBound), Self.limits.upperBound)
            // One chain for every size, with values that do nothing at scale 1. Two branches (scaled and not) were two different
            // views to SwiftUI: rotating or resizing the window across them rebuilt the whole app and lost its state, which sent
            // the tour back to its first card.
            let scaled = scale != 1
            let canvasWidth = scaled ? full.width / scale : geo.size.width
            content
                .environment(\.litmusCanvasWidth, canvasWidth > 0 ? canvasWidth : nil)
                .environment(\.litmusScale, scale)
                .safeAreaPadding(scaled ? EdgeInsets(top: insets.top / scale, leading: insets.leading / scale, bottom: insets.bottom / scale, trailing: insets.trailing / scale) : EdgeInsets())
                .frame(width: scaled ? full.width / scale : nil, height: scaled ? full.height / scale : nil)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: scaled ? full.width : nil, height: scaled ? full.height : nil, alignment: .topLeading)
                .offset(x: scaled ? -insets.leading : 0, y: scaled ? -insets.top : 0)
        }
    }
}

extension View {
    /// Shows the 11-inch design in proportion on the 13-inch iPad and the iPad mini.
    func scaledToDevice() -> some View { modifier(DesignScaled()) }
}


/// The words for the device in user-facing copy: "this iPhone" on a phone, "this iPad" on a tablet
enum DeviceKind {
    static var name: String { UIDevice.current.userInterfaceIdiom == .phone ? "iPhone" : "iPad" }
    static var osName: String { UIDevice.current.userInterfaceIdiom == .phone ? "iOS" : "iPadOS" }
}
