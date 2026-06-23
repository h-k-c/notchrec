import AppKit
import SwiftUI

// MARK: - Native frosted glass

/// A real macOS frosted-glass surface: an `NSVisualEffectView` (light aqua
/// vibrancy) that genuinely blurs the desktop behind the window. Clipped to a
/// capsule via its own mask so the corners stay crisp as the pill resizes.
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

/// The Liquid-Glass capsule the whole control bar sits on. Built on three
/// Refactoring-UI / Apple-Liquid-Glass principles:
///
///  1. **Light comes from above** — a bright specular highlight rakes the top
///     edge and fades down; the very bottom carries a faint dark line so the
///     glass reads as having *thickness* instead of being a flat decal.
///  2. **Real elevation, layered** — not one harsh drop shadow but two: a soft
///     ambient shadow for the float, plus a tight contact shadow that grounds it.
///  3. **Don't wash out the content** — all frost/sheen sits *behind* the glyphs
///     (in `.background`), never as an overlay that would desaturate them.
struct PillGlass: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    VisualEffectBackground()
                    // Brighten the frost so dark glyphs stay legible on any wallpaper.
                    Color.white.opacity(0.14)
                    // Top-down specular sheen — the light source.
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.42), location: 0.0),
                            .init(color: .white.opacity(0.08), location: 0.40),
                            .init(color: .clear, location: 0.62),
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                    // Faint grounding shade along the base for glass thickness.
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.82),
                            .init(color: .black.opacity(0.05), location: 1.0),
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                }
                .allowsHitTesting(false)
            )
            // Specular rim: bright on the lit top edge, hairline-faint down the
            // sides, a whisper of dark at the bottom to seal the glass edge.
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0.90), location: 0.0),
                                .init(color: .white.opacity(0.28), location: 0.45),
                                .init(color: .white.opacity(0.06), location: 0.72),
                                .init(color: .black.opacity(0.07), location: 1.0),
                            ],
                            startPoint: .top, endPoint: .bottom
                        ),
                        lineWidth: 1)
            )
            .clipShape(Capsule(style: .continuous))
            // Layered elevation: ambient float + tight contact shadow.
            .shadow(color: .black.opacity(0.20), radius: 22, x: 0, y: 11)
            .shadow(color: .black.opacity(0.12), radius: 4, x: 0, y: 2)
    }
}

extension View {
    func pillGlass() -> some View { modifier(PillGlass()) }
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
