import AppKit
import Combine
import CoreGraphics
import Foundation
import RecorderEngine

@MainActor
final class RecorderViewModel: ObservableObject {

    // MARK: - Published State

    @Published private(set) var state: RecorderState = .idle
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var lastOutput: URL?
    @Published private(set) var errorMessage: String?
    @Published private(set) var permissionMissing: PermissionsService.Kind?
    @Published private(set) var diskWarningBytes: Int64?
    @Published var justFinished = false

    @Published private(set) var displays: [DisplayInfo] = []
    @Published private(set) var windows: [WindowInfo] = []
    @Published private(set) var applications: [AppInfo] = []
    @Published private(set) var cameras: [DeviceInfo] = []
    @Published private(set) var microphones: [DeviceInfo] = []

    @Published var sourceSelection = SourceSelection() { didSet { if sourceSelection.kind != oldValue.kind { syncRegionIndicator() } } }
    @Published var deviceConfig = DeviceConfig() {
        didSet {
            // Central sync point: the pill's menus mutate deviceConfig directly
            // (not via toggleCamera/selectCamera), so the overlay must react to
            // the config itself or those paths silently do nothing.
            // Never start/stop the camera AVCaptureSession mid-recording —
            // a second session on the same device can trigger a GPU resource
            // conflict that kills the ScreenCaptureKit stream ("Capture stopped").
            if deviceConfig.cameraEnabled != oldValue.cameraEnabled
                || deviceConfig.cameraID != oldValue.cameraID {
                if isRecording {
                    if deviceConfig.cameraEnabled {
                        // Re-enable camera mid-recording: the SCStream has been
                        // running long enough that a new AVCaptureSession is safe.
                        syncCameraOverlay(forceShow: true)
                    } else {
                        cameraPreview.hide()
                    }
                    return
                }
                syncCameraOverlay()
            }
        }
    }
    @Published var settings = RecorderSettings.load() {
        didSet {
            guard settings != oldValue else { return }
            // Persist here, not just in the settings window's onChange —
            // settings are also mutated from the pill's menus.
            settings.save()
            // Live-apply overlay appearance changes.
            // Never rebuild the camera overlay mid-recording — a second
            // AVCaptureSession on the same device conflicts with the
            // ScreenCaptureKit stream and triggers "Capture stopped".
            if settings.cameraStyle != oldValue.cameraStyle
                || settings.bubbleDiameterRatio != oldValue.bubbleDiameterRatio {
                guard !isRecording else { return }
                syncCameraOverlay()
            }
        }
    }

    @Published private(set) var annotating = false
    @Published private(set) var paused = false
    @Published private(set) var shotThumbnail: NSImage?
    @Published private(set) var shotToken = 0
    @Published private(set) var lastShotURL: URL?

    // MARK: - Internals

    private let engine = RecorderEngine()
    private let cameraPreview = CameraPreviewController()
    private let annotation = AnnotationOverlayController()
    private let regionSelector = RegionSelectController()
    private let countdown = CountdownController()
    private var eventTask: Task<Void, Never>?
    private var deviceObserverToken: NSObjectProtocol?
    private var errorClearTask: Task<Void, Never>?

    var isRecording: Bool {
        if case .recording = state { return true }
        if case .preparing = state { return true }
        if case .stopping = state { return true }
        return false
    }

    init() {
        subscribeToEvents()
        startDeviceObserver()
    }

    deinit {
        eventTask?.cancel()
        if let token = deviceObserverToken { DeviceCatalog.shared.stopObserving(token) }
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
                    if case .error(let message) = newState { self.endOverlays(); self.showError(message) }
                    else if case .recording = newState { self.errorMessage = nil }
                case .durationUpdated(let seconds):
                    self.elapsed = seconds
                case .finished(let url):
                    self.endOverlays()
                    self.lastOutput = url; self.elapsed = 0; self.justFinished = true
                    NotificationService.recordingSaved(url)
                    if self.settings.exportAudioFile && (self.deviceConfig.micEnabled || self.deviceConfig.systemAudioEnabled) {
                        Task { await AudioExporter.export(from: url) }
                    }
                case .failed(let message):
                    self.endOverlays(); self.showError(message)
                case .lowDiskSpace(let bytesFree):
                    self.diskWarningBytes = bytesFree
                }
            }
        }
    }

    private func startDeviceObserver() {
        deviceObserverToken = DeviceCatalog.shared.startObserving { [weak self] catalog in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.cameras = catalog.cameras
                self.microphones = catalog.microphones
                if self.deviceConfig.cameraID == nil || !catalog.cameras.contains(where: { $0.id == self.deviceConfig.cameraID }) {
                    self.deviceConfig.cameraID = catalog.cameras.first?.id
                }
                if self.deviceConfig.micID == nil || !catalog.microphones.contains(where: { $0.id == self.deviceConfig.micID }) {
                    self.deviceConfig.micID = catalog.microphones.first?.id
                }
            }
        }
    }

    // MARK: - Source / device discovery

    func refreshSources() async {
        cameras = engine.availableCameras()
        microphones = engine.availableMicrophones()
        if deviceConfig.cameraID == nil { deviceConfig.cameraID = cameras.first?.id }
        if deviceConfig.micID == nil { deviceConfig.micID = microphones.first?.id }
        do {
            displays = try await engine.availableDisplays()
            windows = try await engine.availableWindows()
            applications = try await engine.availableApplications()
            if sourceSelection.displayID == nil {
                sourceSelection.displayID = displays.first(where: { $0.isMain })?.id ?? displays.first?.id
            }
            if sourceSelection.windowID == nil { sourceSelection.windowID = windows.first?.id }
            if sourceSelection.appBundleID == nil { sourceSelection.appBundleID = applications.first?.id }
            if permissionMissing == .screen { permissionMissing = nil; errorMessage = nil }
        } catch {
            let e = error as NSError
            let dbg = "CGPreflight=\(CGPreflightScreenCaptureAccess()) | domain=\(e.domain) code=\(e.code) | \(e.localizedDescription)"
            try? dbg.write(to: URL(fileURLWithPath: "/tmp/vl-debug.txt"), atomically: true, encoding: .utf8)
            if PermissionsService.isScreenPermissionError(error) {
                permissionMissing = .screen
                showError(L.screenPermissionHint, autoClear: false)
            }
        }
    }

    // MARK: - Camera / Mic

    func isCameraOn(_ id: String) -> Bool { deviceConfig.cameraEnabled && deviceConfig.cameraID == id }
    func isMicOn(_ id: String) -> Bool { deviceConfig.micEnabled && deviceConfig.micID == id }

    func selectCamera(_ id: String) {
        var config = deviceConfig
        if isCameraOn(id) { config.cameraEnabled = false } else { config.cameraID = id; config.cameraEnabled = true }
        deviceConfig = config
    }

    func selectMic(_ id: String) {
        if isMicOn(id) { deviceConfig.micEnabled = false } else { deviceConfig.micID = id; deviceConfig.micEnabled = true }
    }

    func toggleCamera() {
        var config = deviceConfig
        config.cameraEnabled.toggle()
        if config.cameraEnabled {
            if cameras.isEmpty {
                showError(L.noCameraDetected, autoClear: true)
                return
            }
            if config.cameraID == nil { config.cameraID = cameras.first?.id }
        }
        deviceConfig = config
    }

    func toggleMic() {
        var config = deviceConfig
        config.micEnabled.toggle()
        if config.micEnabled {
            if microphones.isEmpty {
                showError(L.noMicDetected, autoClear: true)
                return
            }
            if config.micID == nil { config.micID = microphones.first?.id }
        }
        deviceConfig = config
    }

    // MARK: - Recording Control

    func toggleRecording() {
        if isRecording {
            // Immediately show finished UI — don't wait for engine to finalize.
            justFinished = true
            Task { await stop() }
        } else if settings.countdownEnabled {
            countdown.begin(from: 3) { [weak self] in Task { await self?.start() } }
        } else {
            Task { await start() }
        }
    }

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

    func selectRegion() {
        regionSelector.onCancelIndicator = { [weak self] in self?.clearRegion() }
        regionSelector.beginSelection { [weak self] selection in
            guard let self, let selection else { return }
            self.sourceSelection.region = selection.rect
            self.sourceSelection.regionDisplayID = selection.displayID
            self.sourceSelection.kind = .region
            self.syncRegionIndicator()
        }
    }

    func clearRegion() {
        sourceSelection.region = nil
        sourceSelection.regionDisplayID = nil
        regionSelector.clearIndicator()
        if sourceSelection.kind == .region { sourceSelection.kind = .display }
    }

    func togglePause() {
        paused.toggle()
        Task { paused ? await engine.pause() : await engine.resume() }
    }

    func toggleAnnotate() {
        annotating.toggle()
        if annotating { annotation.show() } else { annotation.hide() }
    }

    func start() async {
        guard LicenseManager.shared.isUnlocked else {
            showError(L.licenseActivateBeforeRecording, autoClear: true)
            LicenseManager.shared.showActivation = true
            return
        }

        guard let source = CaptureSourceResolver.resolve(source: sourceSelection) else {
            showError(L.selectSourceFirst); return
        }

        if let missing = await PermissionsService.ensure(camera: deviceConfig.cameraEnabled, microphone: deviceConfig.micEnabled) {
            permissionMissing = missing
            showError(L.permissionRequired(for: PermissionsService.label(missing)), autoClear: false)
            return
        }
        permissionMissing = nil; justFinished = false; diskWarningBytes = nil; paused = false

        let config = RecordingConfig(
            source: source, fps: settings.fps, codec: settings.codec, quality: settings.quality,
            resolution: settings.resolution, showsCursor: true, outputDirectory: settings.outputDirectory,
            camera: nil, cameraBubble: settings.bubbleLayout,
            microphone: deviceConfig.micEnabled ? microphones.first(where: { $0.id == deviceConfig.micID }) : nil,
            captureSystemAudio: deviceConfig.systemAudioEnabled
        )
        do {
            errorMessage = nil
            try await engine.start(config)
        } catch {
            cameraPreview.hide()
            if PermissionsService.isScreenPermissionError(error) {
                permissionMissing = .screen
                showError(L.screenPermissionRequiredShort, autoClear: false)
            } else {
                showError(error.localizedDescription)
            }
            return
        }

        // Start camera overlay AFTER SCStream has settled — avoid the GPU
        // contention at startup that triggers "Capture stopped" on macOS 26.
        if deviceConfig.cameraEnabled {
            try? await Task.sleep(nanoseconds: 800_000_000)  // 0.8 s
            guard isRecording else { return }
            syncCameraOverlay(forceShow: true)
        }
    }

    func stop() async {
        endOverlays()
        do { _ = try await engine.stop() } catch { errorMessage = error.localizedDescription }
    }

    // MARK: - Error Banner

    func dismissError() {
        errorClearTask?.cancel()
        errorMessage = nil
        permissionMissing = nil
    }

    func openPermissionSettings() {
        if let kind = permissionMissing { PermissionsService.openSettings(for: kind) }
    }

    // MARK: - Helpers

    private func cameraBubbleDiameter() -> Double {
        let minEdge = NSScreen.main?.frame.height ?? 900
        return max(120, min(360, minEdge * settings.bubbleDiameterRatio))
    }

    /// Rebuilds the camera overlay to match the current config. The overlay
    /// only exists while recording — toggling the camera when idle just arms
    /// it for the next recording. `forceShow` covers `start()`, which runs
    /// before the engine has flipped the state to `.recording`.
    private func syncCameraOverlay(forceShow: Bool = false) {
        cameraPreview.hide()
        guard deviceConfig.cameraEnabled, forceShow || isRecording else { return }
        cameraPreview.show(deviceID: deviceConfig.cameraID, style: settings.cameraStyle,
                           corner: settings.bubbleCorner, diameter: cameraBubbleDiameter())
    }

    private func endOverlays() {
        cameraPreview.hide(); annotation.hide(); annotating = false; paused = false
    }

    private func syncRegionIndicator() {
        let recording: Bool
        switch state {
        case .recording, .preparing, .stopping: recording = true
        default: recording = false
        }
        if sourceSelection.kind == .region, let rect = sourceSelection.region, let id = sourceSelection.regionDisplayID, !recording {
            regionSelector.showIndicator(.init(displayID: id, rect: rect)) { [weak self] sel in
                self?.sourceSelection.region = sel.rect; self?.sourceSelection.regionDisplayID = sel.displayID
            }
        } else {
            regionSelector.hideIndicator()
        }
    }

    private func showError(_ message: String, autoClear: Bool = true) {
        errorMessage = message
        errorClearTask?.cancel()
        guard autoClear else { return }
        errorClearTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            if !Task.isCancelled { self?.errorMessage = nil; self?.permissionMissing = nil }
        }
    }
}
