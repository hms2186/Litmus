//
//  F1CarView.swift
//  The top-down F1 car, drawn once and used by both the timer screen and the Live Activity,
//  so the car on the lock screen is the very same car as the one on the track.
//

import SwiftUI

/// A modern single-seater seen from above, nose to the right: a multi-element front wing, a tapered monocoque, sculpted
/// sidepods, halo and helmet, wide rear wing with a DRS flap, and four tyres ringed in the chosen compound's colour.
/// One Canvas drawing, so it moves around without costing a frame. Scales to any width (aspect 120 : 54).
struct F1CarView: View {
    var ring: Color = .white
    var running = true
    var width: CGFloat = 72

    var body: some View {
        let ring = self.ring
        let running = self.running
            Canvas { context, size in
                // Drawn on a 120 x 54 grid, scaled to the frame
                context.scaleBy(x: size.width / 120, y: size.height / 54)
                let red = Color(red: 225/255, green: 6/255, blue: 0/255)
                let deepRed = Color(red: 150/255, green: 0, blue: 0)
                let carbon = Color(white: 0.09)

                func rrect(_ r: CGRect, _ radius: CGFloat) -> Path { Path(roundedRect: r, cornerRadius: radius, style: .continuous) }

                // Exhaust glow, brighter while the lap runs
                let glow = Path(ellipseIn: CGRect(x: -6, y: 21, width: 34, height: 12))
                context.fill(glow, with: .linearGradient(
                    Gradient(colors: [Color(red: 1, green: 0.82, blue: 0).opacity(running ? 0.55 : 0), Color(red: 1, green: 0.1, blue: 0.14).opacity(running ? 0.75 : 0.2), .clear]),
                    startPoint: CGPoint(x: 28, y: 27), endPoint: CGPoint(x: -6, y: 27)))

                // Tyres: rear 22 x 10, front 18 x 9, each with the compound ring and a hub
                func tyre(_ r: CGRect) {
                    context.fill(rrect(r, 4), with: .color(Color(red: 20/255, green: 20/255, blue: 22/255)))
                    context.stroke(rrect(r.insetBy(dx: 1.6, dy: 1.6), 3), with: .color(ring), lineWidth: 1.4)
                    context.fill(Path(ellipseIn: CGRect(x: r.midX - 3, y: r.midY - 1.6, width: 6, height: 3.2)), with: .color(Color(white: 0.4)))
                }
                tyre(CGRect(x: 20, y: 3, width: 22, height: 10))
                tyre(CGRect(x: 20, y: 41, width: 22, height: 10))
                tyre(CGRect(x: 78, y: 5, width: 18, height: 9))
                tyre(CGRect(x: 78, y: 40, width: 18, height: 9))

                // Suspension arms
                var arms = Path()
                for y in [13.0, 41.0] { arms.move(to: CGPoint(x: 31, y: y)); arms.addLine(to: CGPoint(x: 46, y: 24 + (y > 27 ? 6 : 0))) }
                for y in [14.0, 40.0] { arms.move(to: CGPoint(x: 87, y: y)); arms.addLine(to: CGPoint(x: 76, y: 24 + (y > 27 ? 6 : 0))) }
                context.stroke(arms, with: .color(Color(white: 0.2)), lineWidth: 1.2)

                // Floor
                context.fill(rrect(CGRect(x: 26, y: 13, width: 66, height: 28), 5), with: .color(carbon))

                // Rear wing: mainplane, DRS flap and red endplates
                context.fill(rrect(CGRect(x: 6, y: 8, width: 9, height: 38), 1.5), with: .color(carbon))
                context.fill(rrect(CGRect(x: 4.5, y: 9, width: 3.2, height: 36), 1), with: .color(Color(white: 0.2)))
                context.fill(rrect(CGRect(x: 5, y: 6.5, width: 11, height: 3.5), 1), with: .color(red))
                context.fill(rrect(CGRect(x: 5, y: 44, width: 11, height: 3.5), 1), with: .color(red))
                context.fill(Path(ellipseIn: CGRect(x: 14.5, y: 25.6, width: 2.8, height: 2.8)), with: .color(Color(red: 1, green: 0.1, blue: 0.14)))

                // Sidepods: wide at the inlets, then sweeping in towards the rear (the "coke bottle")
                func pod(_ sign: CGFloat) -> Path {
                    func y(_ v: CGFloat) -> CGFloat { 27 + sign * v }
                    var p = Path()
                    p.move(to: CGPoint(x: 70, y: y(3.5)))
                    p.addQuadCurve(to: CGPoint(x: 62, y: y(12.5)), control: CGPoint(x: 69, y: y(12.5)))
                    p.addLine(to: CGPoint(x: 46, y: y(12)))
                    p.addQuadCurve(to: CGPoint(x: 26, y: y(5)), control: CGPoint(x: 36, y: y(11)))
                    p.addLine(to: CGPoint(x: 26, y: y(3)))
                    p.closeSubpath()
                    return p
                }
                for sign in [CGFloat(-1), 1] {
                    context.fill(pod(sign), with: .linearGradient(Gradient(colors: [red, deepRed]), startPoint: CGPoint(x: 60, y: 14), endPoint: CGPoint(x: 30, y: 40)))
                    context.fill(rrect(CGRect(x: 63, y: sign < 0 ? 15.2 : 35.2, width: 5, height: 3.6), 1.5), with: .color(carbon))
                }

                // Monocoque: a tapered body, wide at the engine cover and narrowing to the nose
                var body = Path()
                let top: [(CGFloat, CGFloat)] = [(16, 22.5), (36, 20.5), (54, 21.5), (74, 24), (96, 25.4), (110, 26.2)]
                body.move(to: CGPoint(x: top[0].0, y: top[0].1))
                for pt in top.dropFirst() { body.addLine(to: CGPoint(x: pt.0, y: pt.1)) }
                body.addQuadCurve(to: CGPoint(x: 110, y: 27.8), control: CGPoint(x: 118, y: 27))
                for pt in top.reversed() { body.addLine(to: CGPoint(x: pt.0, y: 54 - pt.1)) }
                body.closeSubpath()
                context.fill(body, with: .linearGradient(Gradient(colors: [Color(red: 250/255, green: 28/255, blue: 18/255), red, deepRed]),
                                                         startPoint: CGPoint(x: 0, y: 20), endPoint: CGPoint(x: 0, y: 34)))
                // A white stripe down the spine
                context.fill(rrect(CGRect(x: 34, y: 26.2, width: 44, height: 1.6), 0.8), with: .color(.white.opacity(0.85)))

                // Engine cover fin running back to the rear wing
                var fin = Path()
                fin.move(to: CGPoint(x: 18, y: 26.4)); fin.addLine(to: CGPoint(x: 54, y: 26.2))
                fin.addLine(to: CGPoint(x: 54, y: 27.8)); fin.addLine(to: CGPoint(x: 18, y: 27.6)); fin.closeSubpath()
                context.fill(fin, with: .color(Color(white: 0.06)))

                // Airbox, cockpit, halo and helmet
                context.fill(rrect(CGRect(x: 46, y: 24.4, width: 9, height: 5.2), 2.6), with: .color(Color(white: 0.14)))
                context.fill(rrect(CGRect(x: 54, y: 23, width: 16, height: 8), 4), with: .color(.black))
                context.fill(Path(ellipseIn: CGRect(x: 56.3, y: 23.8, width: 6.4, height: 6.4)), with: .color(Color(red: 1, green: 0.82, blue: 0)))
                context.fill(rrect(CGRect(x: 60.2, y: 24.6, width: 2.8, height: 4.8), 1), with: .color(Color(white: 0.08)))
                var halo = Path()
                halo.move(to: CGPoint(x: 55, y: 22.6))
                halo.addQuadCurve(to: CGPoint(x: 68.5, y: 27), control: CGPoint(x: 66, y: 22.6))
                halo.addQuadCurve(to: CGPoint(x: 55, y: 31.4), control: CGPoint(x: 66, y: 31.4))
                context.stroke(halo, with: .color(Color(white: 0.3)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))

                // Front wing: three stacked elements across the full width, red endplates, and a pylon to the nose
                context.fill(rrect(CGRect(x: 101, y: 26, width: 8, height: 2), 1), with: .color(carbon))
                context.fill(rrect(CGRect(x: 107, y: 2.5, width: 4, height: 49), 1.5), with: .color(carbon))
                context.fill(rrect(CGRect(x: 111.5, y: 4, width: 2.6, height: 46), 1), with: .color(Color(white: 0.22)))
                context.fill(rrect(CGRect(x: 114.4, y: 6, width: 2, height: 42), 1), with: .color(Color(white: 0.34)))
                context.fill(rrect(CGRect(x: 105, y: 1, width: 12, height: 3.4), 1), with: .color(red))
                context.fill(rrect(CGRect(x: 105, y: 49.6, width: 12, height: 3.4), 1), with: .color(red))
            }
            .frame(width: width, height: width * 54 / 120)
            .shadow(color: Color.black.opacity(0.6), radius: 4, y: 2)
            .drawingGroup()
    }
}
