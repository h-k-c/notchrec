import AppKit

/// A full-screen, transparent overlay you can draw on with a single-colour pen
/// while recording. Because the screen recorder captures every window on the
/// display, the strokes are burned into the video naturally — no engine
/// involvement. Toggling off clears the strokes and hides the overlay.
@MainActor
final class AnnotationOverlayController {

    private var windows: [NSPanel] = []

    /// Show a transparent draw surface over **every** screen and start accepting
    /// pen strokes (each display gets its own overlay so annotation works on
    /// whichever screen is being recorded).
    func show() {
        hide()
        let screens = NSScreen.screens.isEmpty ? [NSScreen.main].compactMap { $0 } : NSScreen.screens
        for screen in screens {
            let frame = screen.frame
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
            panel.orderFrontRegardless()
            windows.append(panel)
        }
        windows.first?.makeKeyAndOrderFront(nil)
    }

    /// Clear and hide every overlay.
    func hide() {
        for window in windows { window.orderOut(nil) }
        windows.removeAll()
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
