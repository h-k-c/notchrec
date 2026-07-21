import AppKit
import SwiftUI

// MARK: - Native frosted glass

struct VisualEffectBackground: NSViewRepresentable {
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

    private final class CapsuleEffectView: NSVisualEffectView {
        private var maskedHeight: CGFloat = -1
        private var stateObserver: NSKeyValueObservation?
        private var isPinning = false   // guards against KVO → state set → KVO recursion

        override func layout() {
            super.layout()
            let h = bounds.height
            guard h > 0, h != maskedHeight else { return }
            maskedHeight = h
            maskImage = Self.capsuleMask(height: h)
        }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            pinActive()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            for name in [NSApplication.didResignActiveNotification,
                         NSApplication.didBecomeActiveNotification] {
                NotificationCenter.default.addObserver(
                    self, selector: #selector(pinActive), name: name, object: nil)
            }
            if let w = window {
                for name in [NSWindow.didResignKeyNotification,
                             NSWindow.didBecomeKeyNotification] {
                    NotificationCenter.default.addObserver(
                        self, selector: #selector(pinActive), name: name, object: w)
                }
            }
            // KVO on the state property — force it back to .active whenever
            // the system tries to dim the effect (happens when the window is
            // not key, which is always true for a .nonactivatingPanel).
            stateObserver = observe(\.state, options: [.new]) { [weak self] _, change in
                guard let self, !self.isPinning else { return }
                if change.newValue != .active {
                    self.isPinning = true
                    self.state = .active
                    self.isPinning = false
                }
            }
            pinActive()
        }

        @objc private func pinActive() {
            guard !isPinning else { return }
            isPinning = true
            state = .active
            appearance = NSAppearance(named: .aqua)
            keepBackdropLayerAlive()
            isPinning = false
        }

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

// MARK: - Pill glass modifier

struct PillGlass: ViewModifier {
    func body(content: Content) -> some View {
        content
            .modifier(FrostedGlass())
            .contentShape(Capsule(style: .continuous))
    }
}

extension View {
    func pillGlass() -> some View { modifier(PillGlass()) }
}

// MARK: - Simple frosted blur

/// A plain frosted-glass blur without the decorative liquid-glass layers
/// (no top sheen, no whitewash, no multi-stop rim light).  Just the system
/// `NSVisualEffectView` blur, a subtle border, and a soft shadow.
private struct FrostedGlass: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                VisualEffectBackground()
                    .allowsHitTesting(false)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 0.5)
            )
            .clipShape(Capsule(style: .continuous))
            .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
    }
}

// MARK: - Vertical divider

struct PillDivider: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 0.5)
            .fill(Theme.divider)
            .frame(width: 1, height: 26)
            .padding(.horizontal, 4)
    }
}
