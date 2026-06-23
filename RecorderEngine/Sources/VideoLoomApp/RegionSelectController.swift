import AppKit

/// A drag-to-select overlay for region recording. Puts a dimmed selection surface
/// over **every** screen, lets the user drag a rectangle on whichever display
/// they like, and reports both the chosen rect (in that display's local points,
/// top-left origin) **and** the display it was drawn on — so recording crops the
/// right screen even in a multi-display setup. Esc, a click without a drag, or a
/// too-small drag all cancel.
@MainActor
final class RegionSelectController {

    /// The result of a selection: a crop rect in the host display's local points
    /// (top-left origin) plus the display it belongs to.
    struct Selection {
        let displayID: CGDirectDisplayID
        let rect: CGRect
    }

    private var windows: [NSPanel] = []
    private var completion: ((Selection?) -> Void)?

    /// Present the selector over all screens. `completion` fires once with the
    /// chosen selection, or `nil` if cancelled.
    func begin(_ completion: @escaping (Selection?) -> Void) {
        cleanup()
        self.completion = completion

        let screens = NSScreen.screens.isEmpty ? [NSScreen.main].compactMap { $0 } : NSScreen.screens
        for screen in screens {
            let frame = screen.frame
            let panel = SelectPanel(
                contentRect: frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered, defer: false
            )
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.level = .screenSaver   // above everything while selecting
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

            let view = SelectView(frame: NSRect(origin: .zero, size: frame.size))
            view.displayID = screen.displayID
            view.onFinish = { [weak self] selection in self?.finish(selection) }
            view.onCancel = { [weak self] in self?.finish(nil) }
            panel.contentView = view
            panel.setFrame(frame, display: true)
            panel.orderFrontRegardless()
            windows.append(panel)
        }
        windows.first?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        if let first = windows.first?.contentView {
            DispatchQueue.main.async { first.window?.makeFirstResponder(first) }
        }
    }

    private func finish(_ selection: Selection?) {
        let done = completion
        cleanup()
        done?(selection)
    }

    private func cleanup() {
        for window in windows { window.orderOut(nil) }
        windows.removeAll()
        completion = nil
    }
}

private final class SelectPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private extension NSScreen {
    /// The `CGDirectDisplayID` backing this screen.
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
            ?? CGMainDisplayID()
    }
}

/// Dim overlay + live selection rectangle. Flipped coordinates so the reported
/// rect is already top-left-origin display points.
private final class SelectView: NSView {
    var onFinish: ((RegionSelectController.Selection) -> Void)?
    var onCancel: (() -> Void)?
    var displayID: CGDirectDisplayID = CGMainDisplayID()

    private var start: NSPoint?
    private var currentRect: NSRect = .zero
    private var dragging = false

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseDown(with event: NSEvent) {
        start = convert(event.locationInWindow, from: nil)
        currentRect = .zero
        dragging = true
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
        dragging = false
        if currentRect.width >= 10, currentRect.height >= 10 {
            onFinish?(.init(displayID: displayID, rect: currentRect))
        } else {
            onCancel?()
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onCancel?() }   // Esc
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.35).setFill()
        bounds.fill()

        // Hint banner so the exit/usage is always discoverable.
        if !dragging, currentRect.width < 1 {
            drawHint()
            return
        }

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

    /// Centered "drag to select · Esc to cancel" hint.
    private func drawHint() {
        let text = "拖动选择录制区域    ·    Esc 取消"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let padding = NSSize(width: 22, height: 12)
        let box = NSRect(
            x: (bounds.width - size.width) / 2 - padding.width,
            y: (bounds.height - size.height) / 2 - padding.height,
            width: size.width + padding.width * 2,
            height: size.height + padding.height * 2
        )
        NSColor.black.withAlphaComponent(0.55).setFill()
        NSBezierPath(roundedRect: box, xRadius: 12, yRadius: 12).fill()
        (text as NSString).draw(
            at: NSPoint(x: box.minX + padding.width, y: box.minY + padding.height),
            withAttributes: attrs
        )
    }
}
