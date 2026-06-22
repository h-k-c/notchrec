import SwiftUI

// MARK: - Aperture orb

/// The VideoLoom mark: a camera-aperture glyph drawn as pure vector, so it stays
/// crisp at the collapsed orb's tiny size and tints with the theme instead of
/// shipping a raster logo. (Original artwork — the aperture is a generic public
/// symbol, not a traced third-party logo.)
struct ApertureOrb: View {
    var diameter: CGFloat = 46

    var body: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [Theme.blueLt, Theme.blue],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
            ApertureBlades()
                .stroke(Color.white,
                        style: StrokeStyle(lineWidth: diameter * 0.052, lineJoin: .round))
                .frame(width: diameter * 0.58, height: diameter * 0.58)
        }
        .frame(width: diameter, height: diameter)
    }
}

/// Six aperture blades — each a wedge between an outer and an inner arc, the set
/// rotated in 60° steps. Stroked (not filled) for the light "E" treatment.
struct ApertureBlades: Shape {
    var blades = 6

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        let inner = outer * 14.0 / 42.0
        let step = 360.0 / Double(blades)
        for k in 0..<blades {
            let a0 = Double(k) * step
            let a1 = a0 + step
            // SwiftUI angles run from +x; our blade angles run clockwise from the
            // top, hence the −90° shift. `clockwise:` is in math convention here.
            let f0 = Angle(degrees: a0 - 90)
            let f1 = Angle(degrees: a1 - 90)
            p.move(to: point(c, outer, a0))
            p.addArc(center: c, radius: outer, startAngle: f0, endAngle: f1, clockwise: false)
            p.addLine(to: point(c, inner, a1))
            p.addArc(center: c, radius: inner, startAngle: f1, endAngle: f0, clockwise: true)
            p.closeSubpath()
        }
        return p
    }

    private func point(_ c: CGPoint, _ rho: CGFloat, _ clockDeg: Double) -> CGPoint {
        let rad = (clockDeg - 90) * .pi / 180
        return CGPoint(x: c.x + rho * CGFloat(cos(rad)), y: c.y + rho * CGFloat(sin(rad)))
    }
}
