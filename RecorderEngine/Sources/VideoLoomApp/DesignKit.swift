import AppKit
import RecorderEngine
import SwiftUI

/// Shared visual tokens for the floating pill, mirroring the designer's widget
/// (`videoloom-widget.html`). The pill is a dark, frosted glass capsule with
/// white-on-dark glyphs, so colours here are fixed (not theme-adaptive).
enum Theme {
    // Palette — matches the widget's CSS custom properties.
    static let blue     = Color(red: 0.231, green: 0.510, blue: 0.965) // #3B82F6
    static let blueLt   = Color(red: 0.376, green: 0.647, blue: 0.980) // #60A5FA
    static let red      = Color(red: 1.000, green: 0.231, blue: 0.188) // #FF3B30
    static let orange   = Color(red: 1.000, green: 0.624, blue: 0.039) // #FF9F0A
    static let green    = Color(red: 0.204, green: 0.816, blue: 0.345) // #34D058
    static let purple   = Color(red: 0.686, green: 0.322, blue: 0.871) // #AF52DE
    static let cyan     = Color(red: 0.188, green: 0.690, blue: 0.780) // #30B0C7

    /// Pale blue wash behind an active source icon (`--blue-pale`).
    static let bluePale = Color(red: 0.376, green: 0.647, blue: 0.980).opacity(0.18)
    /// Subtle hover fill (`--hover`) — dark wash now that the pill is light glass.
    static let hover    = Color.black.opacity(0.06)

    // Ink — glyph/text colours on the new light (Control-Center) glass, replacing
    // the old white-on-dark scheme.
    /// Primary glyph (active hover / key text).
    static let ink      = Color.black.opacity(0.82)
    /// Dimmed glyph (inactive controls).
    static let inkDim   = Color.black.opacity(0.45)
    /// Hairline separators on light glass.
    static let divider  = Color.black.opacity(0.12)

    // Category accents reused by the Settings window.
    static let screen = blue
    static let video  = blueLt
    static let audio  = green

    /// Spring used for the record / control button taps in the widget.
    static let spring = Animation.spring(response: 0.34, dampingFraction: 0.62)
}

// MARK: - Native frosted glass

/// A real macOS frosted-glass surface: an `NSVisualEffectView` (dark HUD
/// vibrancy) that genuinely blurs the desktop behind the window. Clipped to a
/// capsule via its own layer so the corners stay crisp as the pill resizes.
struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .underWindowBackground
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = CapsuleEffectView()
        view.material = material
        view.blendingMode = blending
        view.state = .active
        view.isEmphasized = true
        // Light (aqua) glass — the bright Control-Center look shared with Settings,
        // so dark glyphs read on it on any wallpaper.
        view.appearance = NSAppearance(named: .aqua)
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.blendingMode = blending
    }

    /// Keeps the vibrancy view masked to a pill. Uses `maskImage` (a stretchable
    /// capsule) rather than a `layer.cornerRadius`: the mask image scales *with*
    /// the view every frame, so during a width animation the vibrancy never
    /// flashes its raw rectangle (the corner-radius layer mask lagged a frame and
    /// showed a dark rectangle mid-collapse).
    private final class CapsuleEffectView: NSVisualEffectView {
        private var maskedHeight: CGFloat = -1

        override func layout() {
            super.layout()
            let h = bounds.height
            guard h > 0, h != maskedHeight else { return }
            maskedHeight = h
            maskImage = Self.capsuleMask(height: h)
        }

        /// A height×height rounded-rect image with cap insets, so AppKit stretches
        /// only the middle and the semicircle ends stay crisp at any width.
        private static func capsuleMask(height: CGFloat) -> NSImage {
            let r = height / 2
            let image = NSImage(size: NSSize(width: height, height: height), flipped: false) { rect in
                NSColor.black.setFill()
                NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
                return true
            }
            image.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
            image.resizingMode = .stretch
            return image
        }
    }
}

/// The frosted-glass capsule the whole control bar sits on: native vibrancy, a
/// faint blue-white sheen, a hairline border and a deep ambient shadow.
struct PillGlass: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(VisualEffectBackground())
            .background(Color.white.opacity(0.22))   // lift the frost brighter, Control-Center style
            .overlay(
                Capsule(style: .continuous)
                    .fill(LinearGradient(
                        colors: [Color.white.opacity(0.35), Theme.blue.opacity(0.05)],
                        startPoint: .top, endPoint: .bottom))
                    .allowsHitTesting(false)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.15)],
                                       startPoint: .top, endPoint: .bottom),
                        lineWidth: 1)
            )
            .clipShape(Capsule(style: .continuous))
    }
}

extension View {
    func pillGlass() -> some View { modifier(PillGlass()) }
}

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

// MARK: - Vertical divider

/// Thin vertical separator between pill sections (`.vd`).
struct PillDivider: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 0.5)
            .fill(Theme.divider)
            .frame(width: 1, height: 26)
            .padding(.horizontal, 4)
    }
}

// MARK: - Source icon button (setup bar)

/// Icon button for a capture mode / device picker. Inactive it's a dim glyph;
/// active it lights up in its category `accent` (tinted glyph, filled chip,
/// accent border) and shows what's selected to the right — a chosen window/app's
/// small full-colour `appIcon`, or a small accent `detailGlyph` (device type) for
/// the other pickers. The detail is the only thing that nudges the width.
struct SourceIcon: View {
    var systemName: String
    var appIcon: NSImage? = nil
    var detailGlyph: String? = nil
    var accent: Color = Theme.blueLt
    var isActive: Bool = false
    var iconSize: CGFloat = 15

    @State private var hovering = false

    private var hasDetail: Bool { appIcon != nil || detailGlyph != nil }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: systemName)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(isActive ? accent : (hovering ? Theme.ink : Theme.inkDim))
            Group {
                if let appIcon {
                    Image(nsImage: appIcon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 15, height: 15)
                } else if let detailGlyph {
                    // A small colour-tinted tile so the device glyph reads as a
                    // finished "icon block", matching the full-colour app icon.
                    Image(systemName: detailGlyph)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 16, height: 16)
                        .background(
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .fill(accent.gradient)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5)
                        )
                        // The tile springs in when it changes, rather than swapping hard.
                        .id(detailGlyph)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
        }
        .padding(.horizontal, hasDetail ? 7 : 0)
        .frame(minWidth: 34, maxHeight: .infinity)
        .background(
            Capsule(style: .continuous)
                .fill(isActive ? accent.opacity(0.26) : (hovering ? Theme.hover : .clear))
                .padding(.vertical, 4)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(isActive ? accent.opacity(0.55) : .clear, lineWidth: 1)
                .padding(.vertical, 4)
        )
        .contentShape(Rectangle())
        // A gentle pop the moment a picker becomes active, so selecting feels
        // tactile instead of a hard colour flash.
        .scaleEffect(isActive ? 1.0 : 0.97)
        .animation(.spring(response: 0.34, dampingFraction: 0.62), value: isActive)
        .animation(.spring(response: 0.34, dampingFraction: 0.62), value: detailGlyph)
        .animation(.spring(response: 0.34, dampingFraction: 0.62), value: hasDetail)
        .onHover { hovering = $0 }
    }
}

/// Resolve an application's icon from its bundle identifier (full colour).
@MainActor
func appIcon(for bundleID: String?) -> NSImage? {
    guard let bundleID,
          let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
    else { return nil }
    return NSWorkspace.shared.icon(forFile: url.path)
}

// MARK: - Circular control button (recording bar)

/// Round, borderless control glyph used along the recording bar (pause, mic,
/// screenshot, …). `stop` style gives it the red-tinted destructive look.
struct CircleControl: View {
    let systemName: String
    var size: CGFloat = 38
    var iconSize: CGFloat = 14
    var stop: Bool = false
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: iconSize, weight: .semibold))
                .frame(width: size, height: size)
                .foregroundStyle(stop ? Theme.red
                                 : (hovering ? Theme.ink : Theme.inkDim))
                .background(
                    Circle().fill(fill)
                )
                .contentShape(Circle())
        }
        .buttonStyle(SpringPress())
        .onHover { hovering = $0 }
    }

    private var fill: Color {
        if stop { return Theme.red.opacity(hovering ? 0.26 : 0.14) }
        return hovering ? Theme.hover : .clear
    }
}

/// Plain button chrome plus an elastic shrink-on-press, matching the widget's
/// `.spring` tap animation.
struct SpringPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.84 : 1)
            .animation(Theme.spring, value: configuration.isPressed)
    }
}
