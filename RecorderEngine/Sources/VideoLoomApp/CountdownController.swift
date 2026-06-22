import AppKit

/// A brief "3 · 2 · 1" overlay shown centre-screen before recording starts, so
/// the count itself isn't captured (it finishes, then `completion` kicks off the
/// recording). Click or Esc to cancel.
@MainActor
final class CountdownController {

    private var window: NSWindow?
    private var timer: Timer?
    private var completion: (() -> Void)?

    /// Count down from `seconds`, then call `completion`. Calling again while one
    /// is in flight cancels the previous.
    func begin(from seconds: Int = 3, completion: @escaping () -> Void) {
        cancel()
        self.completion = completion

        let screen = NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let panel = CancelPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .screenSaver
        panel.hasShadow = false

        let view = CountdownView(frame: NSRect(origin: .zero, size: frame.size))
        view.value = seconds
        view.onCancel = { [weak self] in self?.cancel() }
        panel.contentView = view
        panel.orderFrontRegardless()
        window = panel

        var remaining = seconds
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self, weak view] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                remaining -= 1
                if remaining <= 0 {
                    let done = self.completion
                    self.cleanup()
                    done?()
                } else {
                    view?.value = remaining
                }
            }
        }
    }

    func cancel() {
        cleanup()
        completion = nil
    }

    private func cleanup() {
        timer?.invalidate(); timer = nil
        window?.orderOut(nil); window = nil
    }
}

private final class CancelPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// Big centred number on a dimmed backdrop, popping on each change.
private final class CountdownView: NSView {
    var onCancel: (() -> Void)?
    var value: Int = 3 { didSet { needsDisplay = true; pop() } }

    private var scale: CGFloat = 1

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onCancel?() }
    override func keyDown(with event: NSEvent) { if event.keyCode == 53 { onCancel?() } }

    private func pop() {
        scale = 1.35
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.4
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            scale = 1
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.28).setFill()
        bounds.fill()

        let text = "\(value)"
        let size: CGFloat = 160 * scale
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: .bold),
            .foregroundColor: NSColor.white,
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let textSize = str.size()
        str.draw(at: NSPoint(x: bounds.midX - textSize.width / 2,
                             y: bounds.midY - textSize.height / 2))
    }
}
