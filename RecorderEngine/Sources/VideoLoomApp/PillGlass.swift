import AppKit
import SwiftUI

// MARK: - Native frosted glass

/// A real macOS frosted-glass surface: an `NSVisualEffectView` (light aqua
/// vibrancy) that genuinely blurs the desktop behind the window. Clipped to a
/// capsule via its own mask so the corners stay crisp as the pill resizes.
struct VisualEffectBackground: NSViewRepresentable {
    // .popover is the light vibrancy used by macOS menus/popovers — it stays
    // visually stable when the floating panel loses focus, unlike
    // .underWindowBackground which noticeably fades. Commit 504b13e confirmed
    // .popover keeps blur alive on focus loss.
    var material: NSVisualEffectView.Material = .popover
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = CapsuleEffectView()
        view.material = material
        view.blendingMode = blending
        view.state = .active
        view.isEmphasized = true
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

        // AppKit calls this whenever the effective appearance changes, which
        // happens on every window focus-in/out transition. Re-pinning here
        // prevents the system from switching to the inactive material recipe.
        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            pinActive()
        }

        // Wire up window focus notifications once the view has a window. The
        // FloatingPanel has canBecomeMain = false, so AppKit always considers it
        // "inactive" — these observers catch the key-window transitions instead.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            // App-level: fires when another app comes to front / our app returns.
            // This is the signal NSVisualEffectView actually reacts to internally.
            for name in [NSApplication.didResignActiveNotification,
                         NSApplication.didBecomeActiveNotification] {
                NotificationCenter.default.addObserver(
                    self, selector: #selector(pinActive), name: name, object: nil)
            }
            // Window-level backup for key transitions.
            if let w = window {
                for name in [NSWindow.didResignKeyNotification,
                             NSWindow.didBecomeKeyNotification] {
                    NotificationCenter.default.addObserver(
                        self, selector: #selector(pinActive), name: name, object: w)
                }
            }
        }

        @objc private func pinActive() {
            state = .active
            appearance = NSAppearance(named: .aqua)
            keepBackdropLayerAlive()
        }

        // Nudge the private CABackdropLayer into live-sampling mode after every
        // focus transition. Without this, WindowServer flattens the layer tree
        // ~1 s after the window becomes inactive, killing the real-time blur.
        private func keepBackdropLayerAlive() {
            guard let root = layer else { return }
            func findBackdrop(_ l: CALayer) -> CALayer? {
                if NSStringFromClass(type(of: l)).contains("Backdrop") { return l }
                for sub in l.sublayers ?? [] { if let hit = findBackdrop(sub) { return hit } }
                return nil
            }
            guard let backdrop = findBackdrop(root) else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            backdrop.setValue(true, forKey: "windowServerAware")
            backdrop.setValue(false, forKey: "allowsInPlaceFiltering")
            CATransaction.commit()
        }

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

/// The capsule the whole control bar sits on. macOS 26+ uses real Liquid Glass
/// (`glassEffect`). The window is set to .popUpMenu level to keep WindowServer
/// treating it as an always-active surface (same tier as system popovers).
struct PillGlass: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content
                .glassEffect(.clear, in: Capsule(style: .continuous))
                .shadow(color: .black.opacity(0.24), radius: 20, x: 0, y: 11)
                .shadow(color: .black.opacity(0.14), radius: 5, x: 0, y: 2)
                .contentShape(Capsule(style: .continuous))
        } else {
            content
                .modifier(FrostedGlass())
                .contentShape(Capsule(style: .continuous))
        }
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
