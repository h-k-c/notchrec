import AppKit

/// A full-screen, transparent overlay you can draw on with a single-colour pen
/// while recording. Because the screen recorder captures every window on the
/// display, the strokes are burned into the video naturally — no engine
/// involvement. Toggling off clears the strokes and hides the overlay.
@MainActor
final class AnnotationOverlayController {

    private var window: NSPanel?

    /// Show the overlay over the main screen and start accepting pen strokes.
    func show() {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let panel = DrawingPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        // Just *below* the control pill (`.floating`) so its pen button stays
        // clickable to toggle annotation off, but above every normal app window.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = false

        panel.contentView = DrawingView(frame: NSRect(origin: .zero, size: frame.size))
        panel.setFrame(frame, display: true)
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
        window = panel
    }

    /// Clear and hide the overlay.
    func hide() {
        window?.orderOut(nil)
        window = nil
    }
}

/// Borderless panel that can become key so the drawing view receives mouse drags.
private final class DrawingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Freehand pen: collects mouse-drag strokes and renders them in red. Single
/// colour, round caps — the MVP annotate tool.
private final class DrawingView: NSView {
    private var strokes: [[NSPoint]] = []
    private var current: [NSPoint] = []

    private let color = NSColor.systemRed
    private let lineWidth: CGFloat = 4

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        current = [convert(event.locationInWindow, from: nil)]
    }

    override func mouseDragged(with event: NSEvent) {
        current.append(convert(event.locationInWindow, from: nil))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if current.count > 1 { strokes.append(current) }
        current = []
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        color.setStroke()
        for stroke in strokes + [current] {
            guard stroke.count > 1 else { continue }
            let path = NSBezierPath()
            path.lineWidth = lineWidth
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.move(to: stroke[0])
            for point in stroke.dropFirst() { path.line(to: point) }
            path.stroke()
        }
    }
}
