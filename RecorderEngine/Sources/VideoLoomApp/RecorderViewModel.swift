import AppKit
import AVFoundation
import Combine
import CoreGraphics
import Foundation
import RecorderEngine

/// The capture-source families the pill lets you pick between: a whole display,
/// a single window, an application, or a drag-selected region.
enum SourceKind {
    case display
    case window
    case application
    case region
}

/// Main-actor bridge between the SwiftUI views and the `RecorderEngine` actor.
/// Owns all user-facing selection state, mirrors the engine's events into
/// `@Published` properties, and assembles a `RecordingConfig` on start.
@MainActor
final class RecorderViewModel: ObservableObject {

    // Engine state mirrored for the UI.
    @Published private(set) var state: RecorderState = .idle
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var lastOutput: URL?
    @Published private(set) var errorMessage: String?
    /// Set when a required privilege is missing, so the banner can offer a button
    /// straight to the right System Settings pane.
    @Published private(set) var permissionMissing: PermissionsService.Kind?
    /// Free bytes on the output volume once it drops under the warning threshold
    /// while recording (`nil` when fine). Drives the low-disk indicator; the
    /// engine auto-stops if it keeps falling.
    @Published private(set) var diskWarningBytes: Int64?

    /// True from the moment a recording finishes until the user dismisses the
    /// "saved" bar (drives the pill's green done state).
    @Published var justFinished = false

    // Available sources / devices (refreshed when the panel opens).
    @Published private(set) var displays: [DisplayInfo] = []
    @Published private(set) var windows: [WindowInfo] = []
    @Published private(set) var applications: [AppInfo] = []
    @Published private(set) var cameras: [DeviceInfo] = []
    @Published private(set) var microphones: [DeviceInfo] = []

    // User selections.
    @Published var sourceKind: SourceKind = .display {
        didSet { if sourceKind != oldValue { syncRegionIndicator() } }
    }
    @Published var selectedDisplayID: CGDirectDisplayID?
    @Published var selectedWindowID: CGWindowID?
    @Published var selectedAppBundleID: String?
    /// Chosen region (host-display local points, top-left origin), set by the
    /// drag selector.
    @Published var selectedRegion: CGRect?
    /// The display the region was drawn on — recording must crop *this* screen,
    /// not always the main one (else a region on a secondary display crops the
    /// primary's wallpaper and you only see the desktop).
    @Published var selectedRegionDisplayID: CGDirectDisplayID?

    @Published var cameraEnabled = false
    @Published var selectedCameraID: String?
    @Published var micEnabled = false
    @Published var selectedMicID: String?
    @Published var systemAudioEnabled = false

    // Low-frequency settings (defaults; the settings window edits these).
    @Published var settings = RecorderSettings.load()

    var isRecording: Bool {
        if case .recording = state { return true }
        if case .preparing = state { return true }
        if case .stopping = state { return true }
        return false
    }

    /// True while the pen overlay is active (drives the annotate button's lit state).
    @Published private(set) var annotating = false
    /// Real pause state (the engine drops samples and freezes the timer).
    @Published private(set) var paused = false

    /// The most recent screenshot's thumbnail, shown briefly "landing" in the
    /// screenshot button, then cleared. `shotToken` bumps on every capture so the
    /// view can fire the shutter flash even for back-to-back shots.
    @Published private(set) var shotThumbnail: NSImage?
    @Published private(set) var shotToken = 0
    /// File URL of the most recent screenshot (used to mirror the capture effect
    /// into the AuraLink island).
    @Published private(set) var lastShotURL: URL?

    private let engine = RecorderEngine()
    private let cameraPreview = CameraPreviewController()
    private let annotation = AnnotationOverlayController()
    private let regionSelector = RegionSelectController()
    private let countdown = CountdownController()
    private var eventTask: Task<Void, Never>?

    init() {
        subscribeToEvents()
    }

    deinit {
        eventTask?.cancel()
    }

    // MARK: - Events

    private func subscribeToEvents() {
        eventTask = Task { [weak self] in
            guard let engine = self?.engine else { return }
            for await event in await engine.events() {
                guard let self else { return }
                switch event {
                case .stateChanged(let newState):
                    self.state = newState
                    self.syncRegionIndicator()
                    if case .error(let message) = newState {
                        self.endOverlays()
                        self.showError(message)
                    } else if case .recording = newState {
                        self.errorMessage = nil
                    }
                case .durationUpdated(let seconds):
                    self.elapsed = seconds
                case .finished(let url):
                    self.endOverlays()
                    self.lastOutput = url
                    self.elapsed = 0
                    self.justFinished = true
                    NotificationService.recordingSaved(url)
                case .failed(let message):
                    self.endOverlays()
                    self.showError(message)
                case .lowDiskSpace(let bytesFree):
                    self.diskWarningBytes = bytesFree
                }
            }
        }
    }

    // MARK: - Source / device discovery

    /// Refresh the pickers. Cameras/mics are synchronous; windows/apps require
    /// an async ScreenCaptureKit query.
    func refreshSources() async {
        cameras = engine.availableCameras()
        microphones = engine.availableMicrophones()
        if selectedCameraID == nil { selectedCameraID = cameras.first?.id }
        if selectedMicID == nil { selectedMicID = microphones.first?.id }

        do {
            displays = try await engine.availableDisplays()
            windows = try await engine.availableWindows()
            applications = try await engine.availableApplications()
            if selectedDisplayID == nil {
                selectedDisplayID = displays.first(where: { $0.isMain })?.id ?? displays.first?.id
            }
            if selectedWindowID == nil { selectedWindowID = windows.first?.id }
            if selectedAppBundleID == nil { selectedAppBundleID = applications.first?.id }
        } catch {
            errorMessage = "Couldn't list sources: \(error.localizedDescription)"
        }
    }

    // MARK: - Device selection (selection IS the on/off switch)

    func isCameraOn(_ id: String) -> Bool { cameraEnabled && selectedCameraID == id }
    func isMicOn(_ id: String) -> Bool { micEnabled && selectedMicID == id }

    /// Tapping a camera selects it (and turns the bubble on); tapping the active
    /// one turns it off. Only one camera at a time.
    func selectCamera(_ id: String) {
        if isCameraOn(id) {
            cameraEnabled = false
        } else {
            selectedCameraID = id
            cameraEnabled = true
        }
    }

    /// Same single-select toggle semantics for the microphone.
    func selectMic(_ id: String) {
        if isMicOn(id) {
            micEnabled = false
        } else {
            selectedMicID = id
            micEnabled = true
        }
    }

    /// One-tap camera on/off. Turning on picks the first camera if none chosen.
    /// During an active recording this also shows/hides the floating camera bubble
    /// live — the screen recorder captures the bubble naturally (no burn-in), so
    /// toggling it mid-recording makes the camera appear/disappear in the video
    /// without any engine reconfiguration.
    func toggleCamera() {
        cameraEnabled.toggle()
        if cameraEnabled, selectedCameraID == nil {
            selectedCameraID = cameras.first?.id
        }
        guard state == .recording else { return }
        if cameraEnabled {
            let minEdge = (NSScreen.main?.frame.height ?? 900)
            let diameter = max(120, min(360, minEdge * settings.bubbleDiameterRatio))
            cameraPreview.show(deviceID: selectedCameraID,
                               corner: settings.bubbleCorner,
                               diameter: diameter)
        } else {
            cameraPreview.hide()
        }
    }

    /// One-tap microphone on/off. Turning on picks the first mic if none chosen.
    func toggleMic() {
        micEnabled.toggle()
        if micEnabled, selectedMicID == nil {
            selectedMicID = microphones.first?.id
        }
    }

    // MARK: - Control

    func toggleRecording() {
        if isRecording {
            Task { await stop() }
        } else if settings.countdownEnabled {
            // Count down first; the numbers finish before recording starts, so
            // they're never captured.
            countdown.begin(from: 3) { [weak self] in Task { await self?.start() } }
        } else {
            Task { await start() }
        }
    }

    /// Capture a still of the recorded source to the output folder, then surface
    /// its thumbnail briefly (the recording bar plays a shutter flash + "lands the
    /// image in the icon" animation off `shotToken` / `shotThumbnail`).
    func screenshot() {
        Task {
            do {
                let url = try await engine.screenshot()
                lastShotURL = url
                shotThumbnail = NSImage(contentsOf: url)
                shotToken &+= 1
                try? await Task.sleep(nanoseconds: 1_100_000_000)
                shotThumbnail = nil
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Drag-select a screen region; on confirm, switch the source to that region
    /// and leave a movable outline on it.
    func selectRegion() {
        regionSelector.onCancelIndicator = { [weak self] in self?.clearRegion() }
        regionSelector.beginSelection { [weak self] selection in
            guard let self, let selection else { return }
            self.selectedRegion = selection.rect
            self.selectedRegionDisplayID = selection.displayID
            self.sourceKind = .region          // didSet won't fire if already .region…
            self.syncRegionIndicator()          // …so sync explicitly too.
        }
    }

    /// Clear the chosen region and fall back to capturing a whole display.
    func clearRegion() {
        selectedRegion = nil
        selectedRegionDisplayID = nil
        regionSelector.clearIndicator()
        if sourceKind == .region { sourceKind = .display }
    }

    /// Keep the persistent region outline in sync with the current source/state:
    /// visible only when a region is the armed source and we're not recording
    /// (so the outline never ends up in the recording).
    private func syncRegionIndicator() {
        let recording: Bool
        switch state {
        case .recording, .preparing, .stopping: recording = true
        default: recording = false
        }
        if sourceKind == .region, let rect = selectedRegion, let id = selectedRegionDisplayID, !recording {
            regionSelector.showIndicator(.init(displayID: id, rect: rect)) { [weak self] sel in
                self?.selectedRegion = sel.rect
                self?.selectedRegionDisplayID = sel.displayID
            }
        } else {
            regionSelector.hideIndicator()
        }
    }

    /// Pause or resume the recording for real (engine drops samples, timer freezes).
    func togglePause() {
        paused.toggle()
        Task { paused ? await engine.pause() : await engine.resume() }
    }

    /// Toggle the pen overlay (its strokes are captured by the recording).
    func toggleAnnotate() {
        annotating.toggle()
        if annotating { annotation.show() } else { annotation.hide() }
    }

    /// Tear down any on-screen overlays — called whenever recording ends.
    private func endOverlays() {
        cameraPreview.hide()
        annotation.hide()
        annotating = false
        paused = false
    }

    func start() async {
        guard let source = resolveSelectedSource() else {
            showError("先选择要录制的内容")
            return
        }
        // Don't start blind: make sure screen (and camera/mic if enabled) are
        // authorized, prompting where undetermined.
        if let missing = await PermissionsService.ensure(camera: cameraEnabled, microphone: micEnabled) {
            permissionMissing = missing
            showError("需要「\(PermissionsService.label(missing))」权限才能录制", autoClear: false)
            return
        }
        permissionMissing = nil
        justFinished = false
        diskWarningBytes = nil
        paused = false
        let microphone = micEnabled ? microphones.first(where: { $0.id == selectedMicID }) : nil

        // Loom-style camera: show a floating circular preview the screen recorder
        // captures naturally. The engine records the screen only — no burn-in.
        if cameraEnabled {
            // Honour the configured bubble size: ratio of the screen's short edge.
            let minEdge = (NSScreen.main?.frame.height ?? 900)
            let diameter = max(120, min(360, minEdge * settings.bubbleDiameterRatio))
            cameraPreview.show(deviceID: selectedCameraID,
                               corner: settings.bubbleCorner,
                               diameter: diameter)
        }

        let config = RecordingConfig(
            source: source,
            fps: settings.fps,
            codec: settings.codec,
            quality: settings.quality,
            resolution: settings.resolution,
            showsCursor: true,
            outputDirectory: settings.outputDirectory,
            camera: nil,
            cameraBubble: settings.bubbleLayout,
            microphone: microphone,
            captureSystemAudio: systemAudioEnabled
        )

        do {
            errorMessage = nil
            try await engine.start(config)
        } catch {
            cameraPreview.hide()
            showError(error.localizedDescription)
        }
    }

    // MARK: - Error banner

    private var errorClearTask: Task<Void, Never>?

    /// Surface a message on the pill's banner. Generic errors fade on their own;
    /// permission prompts stay until acted on (`autoClear: false`).
    private func showError(_ message: String, autoClear: Bool = true) {
        errorMessage = message
        errorClearTask?.cancel()
        guard autoClear else { return }
        errorClearTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            if !Task.isCancelled {
                self?.errorMessage = nil
                self?.permissionMissing = nil
            }
        }
    }

    /// Dismiss the current banner.
    func dismissError() {
        errorClearTask?.cancel()
        errorMessage = nil
        permissionMissing = nil
    }

    /// Open the System Settings pane for the missing privilege.
    func openPermissionSettings() {
        if let kind = permissionMissing { PermissionsService.openSettings(for: kind) }
    }

    func stop() async {
        endOverlays()
        do {
            _ = try await engine.stop()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Build a `CaptureSource` from the current selection.
    private func resolveSelectedSource() -> CaptureSource? {
        switch sourceKind {
        case .display:
            if let id = selectedDisplayID { return .display(displayID: id) }
            return .mainDisplay
        case .window:
            guard let id = selectedWindowID else { return nil }
            return .window(windowID: id)
        case .application:
            guard let bundleID = selectedAppBundleID else { return nil }
            return .application(bundleID: bundleID)
        case .region:
            guard let rect = selectedRegion else { return nil }
            return .region(displayID: selectedRegionDisplayID ?? CGMainDisplayID(), rect: rect)
        }
    }
}
