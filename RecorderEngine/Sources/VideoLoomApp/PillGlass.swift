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
                if change.newValue != .active {
                    self?.state = .active
                }
            }
            pinActive()
        }

        @objc private func pinActive() {
            state = .active
            appearance = NSAppearance(named: .aqua)
            keepBackdropLayerAlive()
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
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content
                .glassEffect(.clear, in: Capsule(style: .continuous))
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

private struct FrostedGlass: ViewModifier {
    private enum FX {
        static let whitewashOpacity: Double = 0.08
        static let sheenTopOpacity: Double = 0.55
        static let sheenMidOpacity: Double = 0.12
        static let sheenMidStop: Double = 0.34
        static let sheenEndStop: Double = 0.55
        static let groundingStart: Double = 0.72
        static let groundingOpacity: Double = 0.10
        static let rimTopOpacity: Double = 0.95
        static let rimMidOpacity: Double = 0.35
        static let rimMidStop: Double = 0.30
        static let rimFadeStop: Double = 0.60
        static let rimBottomOpacity: Double = 0.10
        static let rimLineWidth: CGFloat = 1.5
        static let shadowAmbientOpacity: Double = 0.30
        static let shadowAmbientRadius: CGFloat = 30
        static let shadowAmbientY: CGFloat = 16
        static let shadowContactOpacity: Double = 0.18
        static let shadowContactRadius: CGFloat = 6
        static let shadowContactY: CGFloat = 3
    }

    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    VisualEffectBackground()
                    Color.white.opacity(FX.whitewashOpacity)
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(FX.sheenTopOpacity), location: 0.0),
                            .init(color: .white.opacity(FX.sheenMidOpacity), location: FX.sheenMidStop),
                            .init(color: .clear, location: FX.sheenEndStop),
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: FX.groundingStart),
                            .init(color: .black.opacity(FX.groundingOpacity), location: 1.0),
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                }
                .allowsHitTesting(false)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(FX.rimTopOpacity), location: 0.0),
                                .init(color: .white.opacity(FX.rimMidOpacity), location: FX.rimMidStop),
                                .init(color: .white.opacity(0.05), location: FX.rimFadeStop),
                                .init(color: .black.opacity(FX.rimBottomOpacity), location: 1.0),
                            ],
                            startPoint: .top, endPoint: .bottom
                        ),
                        lineWidth: FX.rimLineWidth)
            )
            .clipShape(Capsule(style: .continuous))
            .shadow(color: .black.opacity(FX.shadowAmbientOpacity),
                    radius: FX.shadowAmbientRadius, x: 0, y: FX.shadowAmbientY)
            .shadow(color: .black.opacity(FX.shadowContactOpacity),
                    radius: FX.shadowContactRadius, x: 0, y: FX.shadowContactY)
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
