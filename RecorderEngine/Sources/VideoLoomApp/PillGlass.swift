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

/// The capsule the whole control bar sits on. On macOS 26+ this is **real Apple
/// Liquid Glass** (`glassEffect`) — genuinely translucent and refractive, with
/// live specular highlights, not a frosted blur. Older systems fall back to the
/// hand-built frosted-vibrancy capsule below.
struct PillGlass: ViewModifier {
    /// Optional semantic tint (e.g. red while recording).
    var tint: Color? = nil

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content
                // Directional glass "lip": bright on the lit top edge, fading to a
                // faint dark line at the bottom. This bevel is what reads as a real
                // 3-D glass edge (Apple's depth cue) — without filling the body with
                // any white.
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                stops: [
                                    // Softer top highlight so it reads as a curved
                                    // glass edge catching light, not a flat white bar.
                                    .init(color: .white.opacity(0.50), location: 0.0),
                                    .init(color: .white.opacity(0.14), location: 0.30),
                                    .init(color: .clear, location: 0.55),
                                    // Deeper bottom line = thicker-looking glass lip.
                                    .init(color: .black.opacity(0.20), location: 1.0),
                                ],
                                startPoint: .top, endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                )
                // Glyph shadow so icons/text stay legible over the transparent glass.
                .shadow(color: .black.opacity(0.18), radius: 2, x: 0, y: 0.5)
                // NOTE: deliberately NO `.glassEffect`. In a non-activating panel
                // Liquid Glass degrades to a plain frosted blur the moment the app
                // loses focus (Apple bug FB16484811) — that was the "goes blurry on
                // focus loss". With no glass material there's nothing to dim, so the
                // pill stays identical and fully transparent at all times; depth
                // comes entirely from the bevel above + the drop shadow below.
                // Manual layered drop shadow for Apple-like float/elevation — depth
                // comes from these shadows + the bevel above, not from any opaque
                // fill, so the pill stays fully transparent.
                .background(
                    ZStack {
                        Capsule(style: .continuous)
                            .fill(.black.opacity(0.30))
                            .blur(radius: 22)
                            .offset(y: 14)
                        Capsule(style: .continuous)
                            .fill(.black.opacity(0.18))
                            .blur(radius: 6)
                            .offset(y: 4)
                    }
                )
                // glassEffect isn't a hit-testable surface, so an explicit capsule
                // content shape keeps the whole pill draggable (taps still fall
                // through to the buttons — the drag needs 6pt to engage).
                .contentShape(Capsule(style: .continuous))
        } else {
            content
                .modifier(FrostedGlass())
                .contentShape(Capsule(style: .continuous))
        }
    }

    @available(macOS 26.0, *)
    private var glass: Glass {
        // `.clear` — the most transparent Liquid Glass variant (no milky frost).
        // Combined with the pinned controlActiveState below, it stays fully
        // transparent at all times instead of frosting over on focus loss.
        if let tint { return .clear.tint(tint) }
        return .clear
    }
}

extension View {
    func pillGlass(tint: Color? = nil) -> some View { modifier(PillGlass(tint: tint)) }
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
                    // Lighter wash than before so the glass actually reads as
                    // translucent (the wallpaper shows through) rather than a milky
                    // white decal — but enough to keep dark glyphs legible.
                    Color.white.opacity(0.08)
                    // Top-down specular sheen — the light source from above.
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.55), location: 0.0),
                            .init(color: .white.opacity(0.12), location: 0.34),
                            .init(color: .clear, location: 0.55),
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                    // Grounding shade along the base for real glass thickness.
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.72),
                            .init(color: .black.opacity(0.10), location: 1.0),
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                }
                .allowsHitTesting(false)
            )
            // Crisp specular highlight raking the very top edge — the single line
            // that most sells "glass catching light".
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0.95), location: 0.0),
                                .init(color: .white.opacity(0.35), location: 0.30),
                                .init(color: .white.opacity(0.05), location: 0.60),
                                .init(color: .black.opacity(0.10), location: 1.0),
                            ],
                            startPoint: .top, endPoint: .bottom
                        ),
                        lineWidth: 1.5)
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
