//
//  WindowLayout.swift
//  One design shown at the right scale on every iPad. Screens read the window's width from the environment
//  (`litmusCanvasWidth`), so a turn of the device is a single layout pass inside the system's own animation.
//

import SwiftUI
import Combine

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

private struct LitmusTextFitKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

extension EnvironmentValues {
    /// Below 1 only on a closed iPhone Duo: other iPhones show the whole drawing at 85%, the Duo is not scaled (its side
    /// bar must keep the system's size), so its narrow outer screen takes the app's text and drawn squares down instead
    var litmusTextFit: CGFloat {
        get { self[LitmusTextFitKey.self] }
        set { self[LitmusTextFitKey.self] = newValue }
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
            // iPhone Duo is never scaled: the shrunk drawing took the system's side bar with it, into the clock and Wi-Fi,
            // and put its buttons under the 44 pt minimum
            let scale = DeviceKind.isDuo || abs(raw - 1) <= Self.tolerance ? 1 : min(max(raw, Self.limits.lowerBound), Self.limits.upperBound)
            // One chain for every size, with values that do nothing at scale 1. Two branches (scaled and not) were two different
            // views to SwiftUI: rotating or resizing the window across them rebuilt the whole app and lost its state, which sent
            // the tour back to its first card.
            let scaled = scale != 1
            let canvasWidth = scaled ? full.width / scale : geo.size.width
            content
                .environment(\.litmusCanvasWidth, canvasWidth > 0 ? canvasWidth : nil)
                .environment(\.litmusScale, scale)
                .environment(\.litmusTextFit, DeviceKind.isDuo && full.width < 600 ? Self.limits.lowerBound : 1)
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


/// On an iPhone on its side the system puts its bar buttons (Back, Done) 32 pt from the edge. In the layout's units: a phone
/// draws it at 85 %.
enum SystemBarMargin {
    static let sideways: CGFloat = 32 / 0.85
}

extension View {
    /// Tells which side the camera is on when an iPhone is on its side, and again when the phone is turned the other way round
    /// (the size and the safe area stay the same then, so only the scene's own geometry says it).
    func onCameraSide(_ changed: @escaping (_ isLeading: Bool) -> Void) -> some View {
        task {
            guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
            for await orientation in scene.publisher(for: \.effectiveGeometry).map(\.interfaceOrientation).removeDuplicates().values {
                changed(orientation == .landscapeRight)
            }
        }
    }
}

/// The words for the device in user-facing copy: "this iPhone" on a phone, "this iPad" on a tablet
enum DeviceKind {
    static var name: String { UIDevice.current.userInterfaceIdiom == .phone ? "iPhone" : "iPad" }
    static var osName: String { UIDevice.current.userInterfaceIdiom == .phone ? "iOS" : "iPadOS" }

    /// iPhone Duo. Its narrower screen (the outer one) is 466 pt across; no other iPhone is wider than 440 pt
    static var isDuo: Bool {
        guard UIDevice.current.userInterfaceIdiom == .phone,
              let size = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first?.screen.bounds.size
        else { return false }
        return min(size.width, size.height) > 445
    }

    /// Sketch is offered on iPad and on iPhone Duo; other iPhones offer Speak and Type only
    static var canSketch: Bool { UIDevice.current.userInterfaceIdiom != .phone || isDuo }
}
