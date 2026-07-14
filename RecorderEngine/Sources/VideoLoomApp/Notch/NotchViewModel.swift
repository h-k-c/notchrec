import AppKit
import Combine
import SwiftUI

enum NotchStatus: Equatable {
    case closed
    case opened
    case popping
}

enum NotchOpenReason {
    case click
    case hover
    case boot
    case unknown
}

/// Simplified notch view model for VideoLoom's recording island.
/// Holds a direct reference to RecorderViewModel for real-time state.
@MainActor
final class NotchViewModel: ObservableObject {

    // MARK: - Published State

    @Published var status: NotchStatus = .closed
    @Published var openReason: NotchOpenReason = .unknown
    @Published var isHovering: Bool = false

    // MARK: - Geometry

    @Published private(set) var geometry: NotchGeometry
    let spacing: CGFloat = 12
    @Published private(set) var hasPhysicalNotch: Bool

    private static let defaultClosedHeight = ScreenNotchMetrics.fallbackClosedHeight
    private static let defaultClosedWidth: CGFloat = 220

    var deviceNotchRect: CGRect { geometry.deviceNotchRect }
    var screenRect: CGRect { geometry.screenRect }
    var windowHeight: CGFloat { geometry.windowHeight }

    var closedHeight: CGFloat {
        if hasPhysicalNotch {
            let systemHeight = ceil(deviceNotchRect.height)
            return systemHeight > 0 ? systemHeight : Self.defaultClosedHeight
        }
        return Self.defaultClosedHeight
    }

    var closedSize: CGSize {
        CGSize(width: closedWidth, height: closedHeight)
    }

    @Published private(set) var closedWidth: CGFloat

    private var detectedClosedWidth: CGFloat {
        guard hasPhysicalNotch else { return Self.defaultClosedWidth }
        let systemWidth = ceil(deviceNotchRect.width)
        guard systemWidth > 0 else { return Self.defaultClosedWidth }
        // Use exact physical notch width — no extra padding.
        return systemWidth
    }

    /// Dynamic opened size based on recording state
    var openedSize: CGSize {
        let maxHeight = screenRect.height - 120
        let fallbackHeight: CGFloat = openReason == .hover ? 56 : 66
        let measuredHeight = openedMeasuredHeight ?? fallbackHeight
        return CGSize(
            width: closedWidth,
            height: min(maxHeight, max(closedHeight + 8, measuredHeight))
        )
    }

    @Published private(set) var openedMeasuredHeight: CGFloat?

    // MARK: - Recording State (direct from model)

    weak var model: RecorderViewModel?

    @Published var isRecording: Bool = false
    @Published var isPaused: Bool = false
    @Published var elapsed: TimeInterval = 0
    @Published var micEnabled: Bool = false
    @Published var cameraEnabled: Bool = false
    @Published var annotating: Bool = false
    var justFinished: Bool { model?.justFinished ?? false }
    var lastOutput: URL? { model?.lastOutput }

    // MARK: - Animation

    var animation: Animation { .easeOut(duration: 0.25) }

    // MARK: - Private

    private var cancellables = Set<AnyCancellable>()
    private let events: EventMonitors
    private var hoverTimer: DispatchWorkItem?
    private let hoverActivationDelay: TimeInterval = 0.24

    @Published var shouldHide: Bool = true

    /// Whether this panel has no physical notch to nest into.
    /// On external screens the panel should always stay opened — no collapse/expand.
    var isStaticPanel: Bool { !hasPhysicalNotch }

    var shouldHideWindowPresentation: Bool { shouldHide }

    var closedPresentationOffsetY: CGFloat { 0 }

    // MARK: - Initialization

    init(
        deviceNotchRect: CGRect,
        screenRect: CGRect,
        windowHeight: CGFloat,
        hasPhysicalNotch: Bool,
        model: RecorderViewModel
    ) {
        self.model = model
        self.geometry = NotchGeometry(
            deviceNotchRect: deviceNotchRect,
            screenRect: screenRect,
            windowHeight: windowHeight
        )
        self.hasPhysicalNotch = hasPhysicalNotch
        self.closedWidth = {
            guard hasPhysicalNotch else { return Self.defaultClosedWidth }
            let systemWidth = ceil(deviceNotchRect.width)
            guard systemWidth > 0 else { return Self.defaultClosedWidth }
            // Wider than physical notch for better content fit.
            return systemWidth + 88
        }()
        self.events = EventMonitors.shared
        setupEventHandlers()
    }

    func updateScreenGeometry(
        deviceNotchRect: CGRect,
        screenRect: CGRect,
        windowHeight: CGFloat,
        hasPhysicalNotch: Bool
    ) {
        let updated = NotchGeometry(
            deviceNotchRect: deviceNotchRect,
            screenRect: screenRect,
            windowHeight: windowHeight
        )
        guard updated != geometry || hasPhysicalNotch != self.hasPhysicalNotch else { return }
        geometry = updated
        self.hasPhysicalNotch = hasPhysicalNotch
        openedMeasuredHeight = nil
    }

    // MARK: - Event Handling

    private func setupEventHandlers() {
        events.mouseLocation
            .throttle(for: .milliseconds(16), scheduler: DispatchQueue.main, latest: true)
            .sink { [weak self] location in
                self?.handleMouseMove(location)
            }
            .store(in: &cancellables)

        events.mouseDown
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event in
                self?.handleMouseDown(event)
            }
            .store(in: &cancellables)

        // Sync recording state from model → NotchViewModel @Published properties.
        if let model {
            model.$elapsed
                .receive(on: DispatchQueue.main)
                .sink { [weak self] value in self?.elapsed = value }
                .store(in: &cancellables)

            model.$state
                .receive(on: DispatchQueue.main)
                .sink { [weak self] state in
                    self?.isRecording = (state == .recording || state == .preparing || state == .stopping)
                }
                .store(in: &cancellables)

            model.$paused
                .receive(on: DispatchQueue.main)
                .sink { [weak self] value in self?.isPaused = value }
                .store(in: &cancellables)

            model.$annotating
                .receive(on: DispatchQueue.main)
                .sink { [weak self] value in self?.annotating = value }
                .store(in: &cancellables)

            model.$deviceConfig
                .receive(on: DispatchQueue.main)
                .sink { [weak self] config in
                    self?.micEnabled = config.micEnabled
                    self?.cameraEnabled = config.cameraEnabled
                }
                .store(in: &cancellables)

            Publishers.CombineLatest(model.$state, model.$justFinished)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] state, justFinished in
                    guard let self else { return }
                    let hide: Bool

                    // If recording just finished, keep notch open showing finished content.
                    if justFinished {
                        hide = false
                        if status == .closed { notchOpen(reason: .unknown) }
                    } else {
                        switch state {
                        case .recording, .preparing:
                            hide = false
                            // Auto-expand notch when recording starts.
                            if status == .closed { notchOpen(reason: .unknown) }
                        case .stopping:
                            hide = false
                        case .idle, .error:
                            hide = true
                            if !isStaticPanel, status == .opened { notchClose() }
                        }
                    }
                    self.shouldHide = hide
                }
                .store(in: &cancellables)
        }
    }

    private func handleMouseMove(_ location: CGPoint) {
        // Static panel (external screen): no hover expand.
        guard !isStaticPanel else { return }

        let inNotch = isPointInHoverTrigger(location)
        let inOpened = status == .opened && geometry.isPointInOpenedPanel(location, size: openedSize)
        let newHovering = inNotch || inOpened

        guard newHovering != isHovering else { return }
        isHovering = newHovering

        hoverTimer?.cancel()
        hoverTimer = nil

        // No auto-collapse on hover leave — only click on notch toggles.

        // Start hover timer to auto-expand (only when closed and not recording)
        if isHovering && (status == .closed || status == .popping) {
            let workItem = DispatchWorkItem { [weak self] in
                self?.performDeferredHoverOpenIfNeeded()
            }
            hoverTimer = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + hoverActivationDelay, execute: workItem)
        }
    }

    private func handleMouseDown(_ event: NSEvent) {
        // No-op: clicking outside the notch does NOT close it.
        // Only clicking ON the notch toggles open/close (handled by SwiftUI tap gesture).
    }

    func isPointInHoverTrigger(_ point: CGPoint) -> Bool {
        closedScreenRect.insetBy(dx: -10, dy: -5).contains(point)
    }

    private var closedScreenRect: CGRect {
        CGRect(
            x: screenRect.midX - closedSize.width / 2,
            y: screenRect.maxY - closedSize.height,
            width: closedSize.width,
            height: closedSize.height
        )
    }

    // MARK: - Actions

    func notchOpen(reason: NotchOpenReason = .unknown) {
        hoverTimer?.cancel()
        hoverTimer = nil
        openReason = reason
        status = .opened
        // Keep previous measured height to avoid fallback→measured jump.
    }

    func notchClose() {
        guard !isStaticPanel else { return }
        status = .closed
        openedMeasuredHeight = nil
    }

    func performDeferredHoverOpenIfNeeded() {
        guard isHovering else { return }
        guard status == .closed || status == .popping else { return }
        notchOpen(reason: .hover)
    }

    func performBootAnimation() {
        notchOpen(reason: .boot)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self, self.openReason == .boot else { return }
            self.notchClose()
        }
    }

    func updateOpenedMeasuredHeight(_ height: CGFloat?) {
        let sanitized = height.map { max(closedHeight, ceil($0)) }
        guard sanitized != openedMeasuredHeight else { return }
        openedMeasuredHeight = sanitized
    }

    // MARK: - Recording Actions (direct calls to model)

    func toggleRecording() { model?.toggleRecording() }
    func togglePause() { model?.togglePause() }
    func toggleMic() { model?.toggleMic() }
    func toggleCamera() { model?.toggleCamera() }
    func toggleAnnotate() { model?.toggleAnnotate() }
    func screenshot() { model?.screenshot() }

    func revealFile() {
        guard let url = model?.lastOutput else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
        model?.justFinished = false
    }

    func dismissFinished() {
        model?.justFinished = false
    }
}
