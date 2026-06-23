import AppKit
import ObjectiveC.runtime
import SwiftUI

/// The floating control pill window. A borderless, always-on-top panel hosting
/// `ControlPanelView` (the designer's glass capsule). It auto-sizes to the
/// SwiftUI content — staying horizontally centred and pinned near the bottom of
/// the screen — and is draggable by its glass background.
@MainActor
final class IslandWindow: NSObject, NSWindowDelegate {

    private let panel: FloatingPanel
    private let hosting: FirstMouseHostingView<PillHost>
    private let bottomMargin: CGFloat = 40
    private var didPosition = false

    init(model: RecorderViewModel) {
        _ = FloatingPanel.forceActiveAppearance   // install the runtime override once
        panel = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 96),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false                       // SwiftUI draws the pill's shadow.
        // Dragging is handled explicitly by a SwiftUI DragGesture in the pill (so a
        // drag-release is never mistaken for a tap), not by AppKit's background drag.
        panel.isMovableByWindowBackground = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        // Forward-declared so PillHost can call back into us once it lays out.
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

    /// Cursor offset from the window's bottom-left, captured once when a drag
    /// begins. `nil` means no drag is in progress.
    private var dragGrabOffset: CGSize?

    /// Follow the cursor. Tracking the *absolute* mouse position
    /// (`NSEvent.mouseLocation`, in screen coords) is the key fix: SwiftUI's drag
    /// `translation` is measured relative to the window, so once we start moving
    /// the window the coordinate origin moves too and the translation oscillates —
    /// that was the violent flicker. Screen coords don't move with the window.
    /// No clamping, so the pill can cross onto another display; `endDrag`
    /// re-anchors it to wherever it lands.
    func dragMoved() {
        let mouse = NSEvent.mouseLocation
        let frame = panel.frame
        let grab = dragGrabOffset ?? CGSize(width: mouse.x - frame.minX,
                                            height: mouse.y - frame.minY)
        dragGrabOffset = grab
        let origin = NSPoint(x: mouse.x - grab.width, y: mouse.y - grab.height)
        // Suppress windowDidMove's anchor bookkeeping mid-drag; endDrag does it.
        isApplyingAnchor = true
        panel.setFrameOrigin(origin)
        isApplyingAnchor = false
    }

    /// Drag finished: adopt the pill's resting bottom-centre as the new anchor and
    /// switch clamping to whatever screen it now lives on.
    func endDrag() {
        dragGrabOffset = nil
        let frame = panel.frame
        anchor = NSPoint(x: frame.midX, y: frame.minY)
        if let screen = bestScreen(for: frame) {
            targetVisible = screen.visibleFrame
        }
    }

    /// The user dragged the pill. Adopt the new position as the anchor and follow
    /// it onto whatever screen it now sits on, so it stays put on release instead
    /// of snapping back to the primary screen.
    func windowDidMove(_ notification: Notification) {
        guard didPosition, !isApplyingAnchor else { return }
        let frame = panel.frame
        anchor = NSPoint(x: frame.midX, y: frame.minY)
        if let screen = bestScreen(for: frame) {
            targetVisible = screen.visibleFrame
        }
    }

    /// The screen the pill mostly lives on: the one containing its centre, else
    /// the one it overlaps most.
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

    /// The pill's desired bottom-centre point (screen coords). All sizing pins
    /// the pill to this anchor so resizes never let it drift. Updated when the
    /// user drags the window.
    private var anchor: NSPoint = .zero
    /// The chosen screen's visible frame, used for clamping.
    private var targetVisible: NSRect = NSRect(x: 0, y: 0, width: 1440, height: 900)

    /// Show the pill centred along the bottom of the primary screen (the one with
    /// the menu bar, at origin .zero) — never an external display that happens to
    /// be the active screen at launch.
    func show() {
        let visible = primaryVisibleFrame
        targetVisible = visible
        anchor = NSPoint(x: visible.midX, y: visible.minY + bottomMargin)
        didPosition = true
        applyAnchor(size: panel.frame.size)
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
    }

    /// The menu-bar screen's visible frame. The primary display always sits at
    /// origin (0, 0); fall back to the active or first screen.
    private var primaryVisibleFrame: NSRect {
        let primary = NSScreen.screens.first(where: { $0.frame.origin == .zero })
            ?? NSScreen.main ?? NSScreen.screens.first
        return primary?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    /// The pill stays put while recording; nothing to collapse. Bring it forward
    /// so it's never hidden behind the captured app.
    func setRecording(_ recording: Bool) {
        panel.orderFrontRegardless()
    }

    // MARK: - Sizing

    private var isApplyingAnchor = false

    /// Resize the panel to the SwiftUI content. Re-pin to the pill's *current*
    /// bottom-centre so a resize keeps the pill where it is — including wherever
    /// the user dragged it — instead of snapping back to the launch anchor.
    ///
    /// `.fixedSize()` reports the SwiftUI size in one jump to its *final* value,
    /// not per animation frame — so applying it instantly made the window snap to
    /// the target size while the content was still scaling, clipping the row on
    /// collapse. The fix: give the window its **own** non-blocking frame animation
    /// (`animator()`), so it eases between sizes in step with the content's scale
    /// instead of teleporting. Collapse and expand are symmetric — same motion,
    /// reversed — and the bottom-centre anchor keeps the orb fixed in place.
    private func fit(to size: CGSize) {
        guard size.width > 1, size.height > 1 else { return }
        guard didPosition else { panel.setContentSize(size); return }
        anchor = NSPoint(x: panel.frame.midX, y: panel.frame.minY)
        // The window's transparent bounds are invisible, so its timing can differ
        // from the (unified) content morph without looking inconsistent — and it
        // *must*, to stay ≥ the content at every instant. Otherwise the glass
        // capsule (sized to the SwiftUI frame) is clipped to the smaller window's
        // rectangle, which is the "expands into a rectangle, then spreads" glitch.
        //   • Expanding: window leads (easeOut, fast off the mark) so there's room
        //     before the content springs out.
        //   • Collapsing: window lags (easeIn) so it keeps enclosing the still-
        //     shrinking content.
        let shrinking = size.width < panel.frame.width - 0.5
        applyAnchor(size: size,
                    timing: shrinking ? .easeIn : .easeOut,
                    duration: shrinking ? 0.5 : 0.34)
    }

    /// Place a window of `size` so its bottom-centre sits on `anchor`. When
    /// `timing` is non-nil the panel eases to the new frame on its own timeline
    /// (non-blocking, unlike `setFrame(_:display:animate:)`); when nil it snaps.
    private func applyAnchor(size: CGSize,
                             timing: CAMediaTimingFunctionName? = nil,
                             duration: TimeInterval = 0.42) {
        var origin = NSPoint(x: anchor.x - size.width / 2, y: anchor.y)
        clamp(&origin, size: size)
        let frame = NSRect(origin: origin, size: size)
        isApplyingAnchor = true
        if let timing {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = duration
                ctx.timingFunction = CAMediaTimingFunction(name: timing)
                panel.animator().setFrame(frame, display: true)
            } completionHandler: { [weak self] in
                MainActor.assumeIsolated { self?.isApplyingAnchor = false }
            }
        } else {
            panel.setFrame(frame, display: true, animate: false)
            isApplyingAnchor = false
        }
    }

    private func clamp(_ origin: inout NSPoint, size: CGSize) {
        let visible = targetVisible
        origin.x = min(max(origin.x, visible.minX + 4), visible.maxX - size.width - 4)
        origin.y = min(max(origin.y, visible.minY + 4), visible.maxY - size.height - 4)
    }
}

/// Borderless panel that can still become key so embedded SwiftUI controls
/// (menus, buttons) receive clicks.
private final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Force this panel to always report an *active* appearance. macOS dims
    /// vibrancy / Liquid Glass into a plain frosted blur when the host window goes
    /// inactive — and a non-activating panel goes inactive the instant you click
    /// another app (Apple bug FB16484811). `hasActiveAppearance` drives that, but
    /// it isn't overridable in Swift, so we add an override at runtime *scoped to
    /// this subclass only* (no global AppKit swizzle). Runs once.
    static let forceActiveAppearance: Void = {
        let sel = NSSelectorFromString("hasActiveAppearance")
        guard let base = class_getInstanceMethod(NSWindow.self, sel) else { return }
        let block: @convention(block) (AnyObject) -> Bool = { _ in true }
        let imp = imp_implementationWithBlock(block)
        class_addMethod(FloatingPanel.self, sel, imp, method_getTypeEncoding(base))
    }()
}

/// Hosting view that accepts the *first* mouse click. Without this, a
/// non-activating panel that isn't already key — e.g. right after the user drags
/// the collapsed pill onto another display — swallows the first click just to
/// become key, so the orb appeared unclickable until a second tap.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    required init(rootView: Content) { super.init(rootView: rootView) }
    @available(*, unavailable) @MainActor required dynamic init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// Wraps `ControlPanelView` with transparent padding (room for the shadow) and
/// reports its rendered size back to the window so the panel can track it.
struct PillHost: View {
    @ObservedObject var model: RecorderViewModel
    let onSize: (CGSize) -> Void
    let onDrag: () -> Void
    let onDragEnd: () -> Void

    /// Overall zoom for the whole pill — the controls are authored at their
    /// natural point sizes and scaled up here as one unit, so proportions stay
    /// exact. The window is told the *scaled* size so it never clips the content.
    private let scale: CGFloat = 1.12
    /// Natural (un-scaled) size measured from the content, used to give the scaled
    /// view a correctly-sized layout slot.
    @State private var natural: CGSize = .zero

    var body: some View {
        ControlPanelView(model: model)
            .fixedSize()
            // Generous transparent margin: during a fast collapse/expand the
            // window follows the animating width a frame behind, and too little
            // margin let the rectangular window edge clip the capsule into a sharp
            // dark rectangle. This keeps the window comfortably larger than the pill.
            .padding(.horizontal, 60)
            .padding(.vertical, 40)
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { report(proxy.size) }
                        .onChange(of: proxy.size) { _, newValue in report(newValue) }
                }
            )
            .scaleEffect(scale, anchor: .center)
            .frame(width: natural.width * scale, height: natural.height * scale)
            // Drag anywhere on the pill (and its transparent margin) to move the
            // window. Attached *outside* the scaleEffect so hit-testing isn't
            // distorted by the zoom — that's what stopped the expanded bar from
            // dragging. `minimumDistance: 6` keeps a stationary press a tap, so the
            // embedded buttons/menus still work via the simultaneous gesture.
            .simultaneousGesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { _ in onDrag() }
                    .onEnded { _ in onDragEnd() }
            )
            .preferredColorScheme(.light)
            // Force the glass to always render in its *active* appearance. The pill
            // lives in a non-activating panel, so when another app is frontmost the
            // window goes inactive and Liquid Glass would dim into a frosted state
            // ("goes blurry on focus loss"). Pinning controlActiveState keeps it the
            // same high-transparency look as the system Control Center at all times.
            .environment(\.controlActiveState, .active)
    }

    /// Cache the natural size and hand the window the scaled footprint.
    private func report(_ size: CGSize) {
        natural = size
        onSize(CGSize(width: size.width * scale, height: size.height * scale))
    }
}
