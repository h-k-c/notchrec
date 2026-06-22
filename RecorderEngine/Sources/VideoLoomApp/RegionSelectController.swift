import AppKit

/// A drag-to-select overlay for region recording: dims the main screen, lets the
/// user drag a rectangle, and reports it in the display's local points
/// (top-left origin) — exactly what `RecorderEngine`'s `.region` source expects.
/// Esc (or a too-small drag) cancels.
@MainActor
final class RegionSelectController {

    private var window: NSWindow?
    private var completion: ((CGRect?) -> Void)?

    /// Present the selector over the main screen. `completion` fires once with the
    /// chosen rect, or `nil` if cancelled.
    func begin(_ completion: @escaping (CGRect?) -> Void) {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        self.completion = completion

        let panel = SelectPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .screenSaver   // above everything while selecting

        let view = SelectView(frame: NSRect(origin: .zero, size: frame.size))
        view.onFinish = { [weak self] rect in self?.finish(rect) }
        panel.contentView = view
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        panel.orderFrontRegardless()
        DispatchQueue.main.async { panel.makeFirstResponder(view) }
        window = panel
    }

    private func finish(_ rect: CGRect?) {
        window?.orderOut(nil)
        window = nil
        completion?(rect)
        completion = nil
    }
}

private final class SelectPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// Dim overlay + live selection rectangle. Flipped coordinates so the reported
/// rect is already top-left-origin display points.
private final class SelectView: NSView {
    var onFinish: ((CGRect?) -> Void)?

    private var start: NSPoint?
    private var currentRect: NSRect = .zero

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseDown(with event: NSEvent) {
        start = convert(event.locationInWindow, from: nil)
        currentRect = .zero
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        let p = convert(event.locationInWindow, from: nil)
        currentRect = NSRect(x: min(start.x, p.x), y: min(start.y, p.y),
                             width: abs(p.x - start.x), height: abs(p.y - start.y))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if currentRect.width >= 10, currentRect.height >= 10 {
            onFinish?(currentRect)
        } else {
            onFinish?(nil)
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onFinish?(nil) }   // Esc
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.35).setFill()
        bounds.fill()
        guard currentRect.width > 0, currentRect.height > 0 else { return }
        // Punch a clear hole for the selection.
        NSColor.clear.setFill()
        currentRect.fill(using: .copy)
        NSColor.controlAccentColor.setStroke()
        let border = NSBezierPath(rect: currentRect)
        border.lineWidth = 2
        border.stroke()

        let label = "\(Int(currentRect.width)) × \(Int(currentRect.height))"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]
        label.draw(at: NSPoint(x: currentRect.minX + 4, y: currentRect.minY + 4), withAttributes: attrs)
    }
}
