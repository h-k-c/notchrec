import AppKit

/// Region capture UI, in two phases:
///
/// 1. **Selection** — a dimmed surface over every screen; drag to create a
///    rectangle. Reports both the rect (display-local points, top-left origin)
///    and the display it was drawn on, so recording crops the right screen.
/// 2. **Indicator** — once a region exists, a persistent, movable & resizable
///    outline sits on it (like the macOS screenshot marquee). Dragging it moves
///    the region, dragging a corner resizes it, and every change is reported back
///    live. The indicator is hidden while recording so it isn't captured.
@MainActor
final class RegionSelectController {

    /// A crop rect in the host display's local points (top-left origin) plus the
    /// display it belongs to.
    struct Selection {
        let displayID: CGDirectDisplayID
        let rect: CGRect
    }

    private var selectWindows: [NSPanel] = []
    private var selectCompletion: ((Selection?) -> Void)?

    private var indicator: NSPanel?
    private var indicatorChange: ((Selection) -> Void)?

    // MARK: - Phase 1: drag to select

    /// Present the dim selector over all screens. `completion` fires once with the
    /// chosen selection, or `nil` if cancelled.
    func beginSelection(_ completion: @escaping (Selection?) -> Void) {
        dismissSelection()
        selectCompletion = completion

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
            panel.level = .screenSaver
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

            let view = SelectView(frame: NSRect(origin: .zero, size: frame.size))
            view.displayID = screen.displayID
            view.onFinish = { [weak self] sel in self?.finishSelection(sel) }
            view.onCancel = { [weak self] in self?.finishSelection(nil) }
            panel.contentView = view
            panel.setFrame(frame, display: true)
            panel.orderFrontRegardless()
            selectWindows.append(panel)
        }
        selectWindows.first?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        if let view = selectWindows.first?.contentView {
            DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        }
    }

    private func finishSelection(_ selection: Selection?) {
        let done = selectCompletion
        dismissSelection()
        done?(selection)
    }

    private func dismissSelection() {
        for window in selectWindows { window.orderOut(nil) }
        selectWindows.removeAll()
        selectCompletion = nil
    }

    // MARK: - Phase 2: persistent movable indicator

    /// Show (or move) the persistent region outline at `selection`. `onChange`
    /// fires whenever the user drags or resizes it. Idempotent — calling again
    /// just repositions the existing indicator.
    func showIndicator(_ selection: Selection, onChange: @escaping (Selection) -> Void) {
        indicatorChange = onChange
        guard let frame = Self.globalFrame(for: selection) else { return }

        if let indicator, let view = indicator.contentView as? IndicatorView {
            indicator.setFrame(frame, display: true)
            view.frame = NSRect(origin: .zero, size: frame.size)
            indicator.orderFront(nil)
            return
        }

        let panel = IndicatorPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let view = IndicatorView(frame: NSRect(origin: .zero, size: frame.size))
        view.onChange = { [weak self] in self?.reportIndicatorFrame() }
        view.onCancel = { [weak self] in self?.onCancelIndicator?() }
        panel.contentView = view
        panel.orderFront(nil)
        indicator = panel
    }

    /// Called when the user presses Esc on the indicator (clear the region).
    var onCancelIndicator: (() -> Void)?

    /// Hide the indicator without forgetting the region (e.g. while recording).
    func hideIndicator() {
        indicator?.orderOut(nil)
    }

    /// Remove the indicator entirely.
    func clearIndicator() {
        indicator?.orderOut(nil)
        indicator = nil
        indicatorChange = nil
    }

    /// Convert the indicator panel's current global frame back to a `Selection`
    /// and report it.
    private func reportIndicatorFrame() {
        guard let indicator, let selection = Self.selection(forGlobalFrame: indicator.frame) else { return }
        indicatorChange?(selection)
    }

    // MARK: - Coordinate conversions

    /// Global (bottom-left origin) window frame for a display-local top-left rect.
    private static func globalFrame(for selection: Selection) -> NSRect? {
        guard let screen = NSScreen.screens.first(where: { $0.displayID == selection.displayID }) else {
            return nil
        }
        let f = screen.frame
        let x = f.minX + selection.rect.minX
        let y = f.maxY - selection.rect.maxY
        return NSRect(x: x, y: y, width: selection.rect.width, height: selection.rect.height)
    }

    /// Display-local top-left `Selection` for a global window frame, using the
    /// screen that contains the frame's centre.
    private static func selection(forGlobalFrame frame: NSRect) -> Selection? {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let screen = NSScreen.screens.first(where: { $0.frame.contains(center) })
            ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return nil }
        let f = screen.frame
        let localX = frame.minX - f.minX
        let localY = f.maxY - frame.maxY
        return Selection(
            displayID: screen.displayID,
            rect: CGRect(x: localX, y: localY, width: frame.width, height: frame.height)
        )
    }
}

private final class SelectPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private final class IndicatorPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private extension NSScreen {
    /// The `CGDirectDisplayID` backing this screen.
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
            ?? CGMainDisplayID()
    }
}

// MARK: - Selection (phase 1) view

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

    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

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

        if !dragging, currentRect.width < 1 { drawHint(); return }

        guard currentRect.width > 0, currentRect.height > 0 else { return }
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

// MARK: - Indicator (phase 2) view

/// Persistent, movable & resizable region outline. The panel's window frame *is*
/// the region; this view just draws the chrome and mutates `window.frame` on
/// drag, using global mouse coordinates for jitter-free tracking (same approach
/// as the control pill).
private final class IndicatorView: NSView {
    var onChange: (() -> Void)?
    var onCancel: (() -> Void)?

    /// Corner-handle hit size, in points.
    private let handle: CGFloat = 16
    private let minSize: CGFloat = 48

    private enum Mode { case move, resize(Corner) }
    private enum Corner { case bottomLeft, bottomRight, topLeft, topRight }

    private var mode: Mode = .move
    private var mouseStart: NSPoint = .zero      // global
    private var frameStart: NSRect = .zero       // global window frame

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        mouseStart = NSEvent.mouseLocation
        frameStart = window.frame
        // Decide move vs. which corner from the local click point.
        let p = convert(event.locationInWindow, from: nil)
        mode = corner(at: p).map(Mode.resize) ?? .move
        window.makeFirstResponder(self)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window else { return }
        let now = NSEvent.mouseLocation
        let dx = now.x - mouseStart.x
        let dy = now.y - mouseStart.y
        var f = frameStart

        switch mode {
        case .move:
            f.origin.x += dx
            f.origin.y += dy
        case .resize(let c):
            switch c {
            case .bottomLeft:
                f.origin.x += dx; f.size.width -= dx
                f.origin.y += dy; f.size.height -= dy
            case .bottomRight:
                f.size.width += dx
                f.origin.y += dy; f.size.height -= dy
            case .topLeft:
                f.origin.x += dx; f.size.width -= dx
                f.size.height += dy
            case .topRight:
                f.size.width += dx
                f.size.height += dy
            }
            // Clamp to a minimum, keeping the anchored edge put.
            if f.size.width < minSize {
                if case .resize(let cc) = mode, cc == .bottomLeft || cc == .topLeft {
                    f.origin.x = frameStart.maxX - minSize
                }
                f.size.width = minSize
            }
            if f.size.height < minSize {
                if case .resize(let cc) = mode, cc == .bottomLeft || cc == .bottomRight {
                    f.origin.y = frameStart.maxY - minSize
                }
                f.size.height = minSize
            }
        }

        window.setFrame(f, display: true)
        self.frame = NSRect(origin: .zero, size: f.size)
        needsDisplay = true
        onChange?()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onCancel?() }   // Esc
    }

    /// Which corner (if any) the local point falls in.
    private func corner(at p: NSPoint) -> Corner? {
        let b = bounds
        let left = p.x <= handle, right = p.x >= b.maxX - handle
        let bottom = p.y <= handle, top = p.y >= b.maxY - handle
        if left && bottom { return .bottomLeft }
        if right && bottom { return .bottomRight }
        if left && top { return .topLeft }
        if right && top { return .topRight }
        return nil
    }

    override func draw(_ dirtyRect: NSRect) {
        let accent = NSColor.controlAccentColor
        let inset = bounds.insetBy(dx: 1, dy: 1)

        // Faint fill so the region reads as "armed" without hiding content.
        accent.withAlphaComponent(0.06).setFill()
        inset.fill()

        // Dashed border.
        accent.setStroke()
        let border = NSBezierPath(rect: inset)
        border.lineWidth = 2
        border.setLineDash([6, 4], count: 2, phase: 0)
        border.stroke()

        // Solid corner handles.
        accent.setFill()
        for c in cornerRects() { NSBezierPath(roundedRect: c, xRadius: 2, yRadius: 2).fill() }

        // Size label, bottom-left, on a chip.
        let text = "\(Int(bounds.width)) × \(Int(bounds.height))"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]
        let ts = (text as NSString).size(withAttributes: attrs)
        let chip = NSRect(x: 6, y: 6, width: ts.width + 12, height: ts.height + 6)
        NSColor.black.withAlphaComponent(0.5).setFill()
        NSBezierPath(roundedRect: chip, xRadius: 5, yRadius: 5).fill()
        (text as NSString).draw(at: NSPoint(x: chip.minX + 6, y: chip.minY + 3), withAttributes: attrs)
    }

    private func cornerRects() -> [NSRect] {
        let s = handle * 0.7
        let b = bounds
        return [
            NSRect(x: b.minX, y: b.minY, width: s, height: s),
            NSRect(x: b.maxX - s, y: b.minY, width: s, height: s),
            NSRect(x: b.minX, y: b.maxY - s, width: s, height: s),
            NSRect(x: b.maxX - s, y: b.maxY - s, width: s, height: s),
        ]
    }
}
