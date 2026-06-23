import AppKit
import SwiftUI

// MARK: - Native frosted glass

/// A real macOS frosted-glass surface: an `NSVisualEffectView` (light aqua
/// vibrancy) that genuinely blurs the desktop behind the window. Clipped to a
/// capsule via its own mask so the corners stay crisp as the pill resizes.
struct VisualEffectBackground: NSViewRepresentable {
    // `.popover` is a light, genuinely translucent material (the wallpaper reads
    // through) — far less milky than `.underWindowBackground`, closer to the
    // system Control Center. `state = .active` keeps it identical when unfocused.
    var material: NSVisualEffectView.Material = .popover
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    /// Overall opacity of the frost. Below 1 thins the blur so more of the
    /// wallpaper reads through — the main lever for "more transparent".
    var glassOpacity: CGFloat = 0.62

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = CapsuleEffectView()
        view.material = material
        view.blendingMode = blending
        view.state = .active
        view.isEmphasized = false
        view.alphaValue = glassOpacity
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

/// The capsule the whole control bar sits on. On macOS 26+ this is **real Apple
/// Liquid Glass** (`glassEffect`) — genuinely translucent and refractive, with
/// live specular highlights, not a frosted blur. Older systems fall back to the
/// hand-built frosted-vibrancy capsule below.
struct PillGlass: ViewModifier {
    func body(content: Content) -> some View {
        // Use the NSVisualEffectView path (state = .active + a cleared window
        // background) rather than SwiftUI `glassEffect`. glassEffect degrades to a
        // plain blur when the panel goes inactive (Apple bug FB16484811) — an
        // `NSVisualEffectView` pinned to `.active` does NOT, so the pill keeps the
        // same look whether or not the app is focused.
        content
            .modifier(FrostedGlass())
            .contentShape(Capsule(style: .continuous))
    }
}

extension View {
    func pillGlass() -> some View { modifier(PillGlass()) }
}

// MARK: - Frosted fallback (macOS < 26)

/// Pre-Liquid-Glass capsule: native vibrancy + a top specular sheen, a glass-edge
/// rim and layered elevation shadows. Kept for systems without `glassEffect`.
private struct FrostedGlass: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    VisualEffectBackground()
                    // No white wash — let the translucent material carry the look.
                    // Just a soft top sheen + a grounding base shade for glass depth.
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.15), location: 0.0),
                            .init(color: .white.opacity(0.03), location: 0.28),
                            .init(color: .clear, location: 0.48),
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.74),
                            .init(color: .black.opacity(0.08), location: 1.0),
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                }
                .allowsHitTesting(false)
            )
            // Soft glass-edge rim: gentle top highlight (not a hard white bar),
            // faint dark line at the bottom for thickness.
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0.45), location: 0.0),
                                .init(color: .white.opacity(0.12), location: 0.32),
                                .init(color: .clear, location: 0.60),
                                .init(color: .black.opacity(0.12), location: 1.0),
                            ],
                            startPoint: .top, endPoint: .bottom
                        ),
                        lineWidth: 1)
            )
            .clipShape(Capsule(style: .continuous))
            // Layered elevation: a deep ambient float + a tight contact shadow,
            // strong enough to lift the pill clearly off the wallpaper.
            .shadow(color: .black.opacity(0.30), radius: 30, x: 0, y: 16)
            .shadow(color: .black.opacity(0.18), radius: 6, x: 0, y: 3)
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
