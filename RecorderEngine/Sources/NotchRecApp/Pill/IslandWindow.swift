import AppKit
import SwiftUI

@MainActor
final class IslandWindow: NSObject, NSWindowDelegate {

    private enum Layout {
        static let initialWidth: CGFloat = 520
        static let initialHeight: CGFloat = 96
        static let bottomMargin: CGFloat = 40
        static let fallbackWidth: CGFloat = 1440
        static let fallbackHeight: CGFloat = 900
        static let edgePadding: CGFloat = 4
    }

    private let panel: FloatingPanel
    private let hosting: FirstMouseHostingView<PillHost>
    private var didPosition = false

    init(model: RecorderViewModel) {
        panel = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: Layout.initialWidth, height: Layout.initialHeight),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = false   // Critical: borderless panels auto-hide
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovableByWindowBackground = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        var resize: ((CGSize) -> Void)?
        var drag: (() -> Void)?
        var dragEnd: (() -> Void)?
        hosting = FirstMouseHostingView(rootView: PillHost(
            model: model,
            onSize: { size in resize?(size) },
            onDrag: { drag?() },
            onDragEnd: { dragEnd?() }
        ))
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting

        super.init()
        panel.delegate = self
        resize = { [weak self] size in self?.fit(to: size) }
        drag = { [weak self] in self?.dragMoved() }
        dragEnd = { [weak self] in self?.endDrag() }
    }

    // MARK: - Dragging

    private var dragGrabOffset: CGSize?

    func dragMoved() {
        let mouse = NSEvent.mouseLocation
        let frame = panel.frame
        let grab = dragGrabOffset ?? CGSize(width: mouse.x - frame.minX,
                                            height: mouse.y - frame.minY)
        dragGrabOffset = grab
        let origin = NSPoint(x: mouse.x - grab.width, y: mouse.y - grab.height)
        isApplyingAnchor = true
        panel.setFrameOrigin(origin)
        isApplyingAnchor = false
    }

    func endDrag() {
        dragGrabOffset = nil
        let frame = panel.frame
        anchor = NSPoint(x: frame.midX, y: frame.minY)
        savePosition()
        if let screen = bestScreen(for: frame) {
            targetVisible = screen.visibleFrame
        }
    }

    func windowDidMove(_ notification: Notification) {
        guard didPosition, !isApplyingAnchor else { return }
        let frame = panel.frame
        anchor = NSPoint(x: frame.midX, y: frame.minY)
        savePosition()
        if let screen = bestScreen(for: frame) {
            targetVisible = screen.visibleFrame
        }
    }

    private func bestScreen(for frame: NSRect) -> NSScreen? {
        let center = NSPoint(x: frame.midX, y: frame.midY)
        if let s = NSScreen.screens.first(where: { $0.frame.contains(center) }) { return s }
        return NSScreen.screens.max { a, b in overlapArea(a.frame, frame) < overlapArea(b.frame, frame) }
            ?? panel.screen
    }

    private func overlapArea(_ a: NSRect, _ b: NSRect) -> CGFloat {
        let r = a.intersection(b)
        return r.isNull ? 0 : r.width * r.height
    }

    private var anchor: NSPoint = .zero
    private var targetVisible: NSRect = NSRect(x: 0, y: 0,
                                               width: Layout.fallbackWidth,
                                               height: Layout.fallbackHeight)

    /// The pill is a floating HUD, so remember where the user parked it.
    private static let positionKey = "pillOriginX"
    private static let positionKeyY = "pillOriginY"

    private func savePosition() {
        let origin = panel.frame.origin
        UserDefaults.standard.set(Double(origin.x), forKey: Self.positionKey)
        UserDefaults.standard.set(Double(origin.y), forKey: Self.positionKeyY)
    }

    private func savedAnchor() -> NSPoint? {
        guard UserDefaults.standard.object(forKey: Self.positionKey) != nil else { return nil }
        let x = UserDefaults.standard.double(forKey: Self.positionKey)
        let y = UserDefaults.standard.double(forKey: Self.positionKeyY)
        let probe = NSRect(x: x, y: y, width: panel.frame.width, height: panel.frame.height)
        // Ignore a saved spot that no longer exists (display unplugged, etc.).
        guard NSScreen.screens.contains(where: { $0.frame.intersects(probe) }) else { return nil }
        return NSPoint(x: x + panel.frame.width / 2, y: y)
    }

    func show() {
        let visible = primaryVisibleFrame
        targetVisible = visible
        // Only home the pill the first time. `show()` runs on every state
        // change (and on click), so re-anchoring here would snap a pill the
        // user dragged somewhere back to the bottom centre.
        if !didPosition {
            anchor = savedAnchor() ?? NSPoint(x: visible.midX,
                                              y: visible.minY + Layout.bottomMargin)
            didPosition = true
            applyAnchor(size: panel.frame.size)
        }
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
    }

    private var primaryVisibleFrame: NSRect {
        let primary = NSScreen.screens.first(where: { $0.frame.origin == .zero })
            ?? NSScreen.main ?? NSScreen.screens.first
        return primary?.visibleFrame ?? NSRect(x: 0, y: 0,
                                               width: Layout.fallbackWidth,
                                               height: Layout.fallbackHeight)
    }

    func hide() {
        panel.orderOut(nil)
    }

    // MARK: - Sizing

    private var isApplyingAnchor = false

    private func fit(to size: CGSize) {
        guard size.width > 1, size.height > 1 else { return }
        guard didPosition else { panel.setContentSize(size); return }
        anchor = NSPoint(x: panel.frame.midX, y: panel.frame.minY)
        applyAnchor(size: size)
    }

    /// The panel never animates its frame. SwiftUI owns all motion: it
    /// animates the content and reports the interpolated size every frame
    /// (via the GeometryReader in `PillHost`), and the panel mirrors each
    /// report synchronously. With a single animation system, collapse and
    /// expand are exact mirrors and the glass always hugs the content —
    /// an AppKit-side animation here would just chase a moving target and
    /// smear every transition.
    private func applyAnchor(size: CGSize) {
        var origin = NSPoint(x: anchor.x - size.width / 2, y: anchor.y)
        clamp(&origin, size: size)
        isApplyingAnchor = true
        panel.setFrame(NSRect(origin: origin, size: size), display: true, animate: false)
        isApplyingAnchor = false
    }

    private func clamp(_ origin: inout NSPoint, size: CGSize) {
        let visible = targetVisible
        let pad = Layout.edgePadding
        origin.x = min(max(origin.x, visible.minX + pad), visible.maxX - size.width - pad)
        origin.y = min(max(origin.y, visible.minY + pad), visible.maxY - size.height - pad)
    }
}

// MARK: - FloatingPanel

private final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override var isKeyWindow: Bool { true }

    // Keep the panel key at all times so NSVisualEffectView stays in its
    // active / emphasized state. Without this, clicking another app would
    // cause the panel to lose key status and the glass effect to dim.
    // `hidesOnDeactivate = false` prevents the window server from hiding
    // the borderless panel during the brief moment between resignKey/makeKey.
    override func resignKey() {
        super.resignKey()
        makeKey()
    }
}

// MARK: - FirstMouseHostingView

private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        appearance = NSAppearance(named: .aqua)
    }

    required init(rootView: Content) {
        super.init(rootView: rootView)
        appearance = NSAppearance(named: .aqua)
    }
    @available(*, unavailable) @MainActor required dynamic init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

// MARK: - PillHost

struct PillHost: View {
    @ObservedObject var model: RecorderViewModel
    let onSize: (CGSize) -> Void
    let onDrag: () -> Void
    let onDragEnd: () -> Void

    private enum Layout {
        static let scale: CGFloat = 1.12
        static let hPadding: CGFloat = 60
        static let vPadding: CGFloat = 40
        static let dragThreshold: CGFloat = 6
    }

    @State private var natural: CGSize = .zero

    var body: some View {
        ControlPanelView(model: model)
            .fixedSize()
            .padding(.horizontal, Layout.hPadding)
            .padding(.vertical, Layout.vPadding)
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { report(proxy.size) }
                        .onChange(of: proxy.size) { _, newValue in report(newValue) }
                }
            )
            .scaleEffect(Layout.scale, anchor: .center)
            .frame(width: natural.width * Layout.scale, height: natural.height * Layout.scale)
            .simultaneousGesture(
                DragGesture(minimumDistance: Layout.dragThreshold)
                    .onChanged { _ in onDrag() }
                    .onEnded { _ in onDragEnd() }
            )
            .preferredColorScheme(.light)
    }

    private func report(_ size: CGSize) {
        natural = size
        onSize(CGSize(width: size.width * Layout.scale, height: size.height * Layout.scale))
    }
}
