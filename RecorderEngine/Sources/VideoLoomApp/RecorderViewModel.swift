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

    @Published var sourceKind: SourceKind = .display { didSet { if sourceKind != oldValue { syncRegionIndicator() } } }
    @Published var selectedDisplayID: CGDirectDisplayID?
    @Published var selectedWindowID: CGWindowID?
    @Published var selectedAppBundleID: String?
    @Published var selectedRegion: CGRect?
    @Published var selectedRegionDisplayID: CGDirectDisplayID?

    @Published var cameraEnabled = false
    @Published var selectedCameraID: String?
    @Published var micEnabled = false
    @Published var selectedMicID: String?
    @Published var systemAudioEnabled = false
    @Published var settings = RecorderSettings.load()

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
                    if self.settings.exportAudioFile && (self.micEnabled || self.systemAudioEnabled) {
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
                if self.selectedCameraID == nil || !catalog.cameras.contains(where: { $0.id == self.selectedCameraID }) {
                    self.selectedCameraID = catalog.cameras.first?.id
                }
                if self.selectedMicID == nil || !catalog.microphones.contains(where: { $0.id == self.selectedMicID }) {
                    self.selectedMicID = catalog.microphones.first?.id
                }
            }
        }
    }

    // MARK: - Source / device discovery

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
            if permissionMissing == .screen { permissionMissing = nil; errorMessage = nil }
        } catch {
            let e = error as NSError
            let dbg = "CGPreflight=\(CGPreflightScreenCaptureAccess()) | domain=\(e.domain) code=\(e.code) | \(e.localizedDescription)"
            try? dbg.write(to: URL(fileURLWithPath: "/tmp/vl-debug.txt"), atomically: true, encoding: .utf8)
            if PermissionsService.isScreenPermissionError(error) {
                permissionMissing = .screen
                showError(L.screenPermissionRequired, autoClear: false)
            }
        }
    }

    // MARK: - Camera / Mic

    func isCameraOn(_ id: String) -> Bool { cameraEnabled && selectedCameraID == id }
    func isMicOn(_ id: String) -> Bool { micEnabled && selectedMicID == id }

    func selectCamera(_ id: String) {
        if isCameraOn(id) { cameraEnabled = false } else { selectedCameraID = id; cameraEnabled = true }
    }

    func selectMic(_ id: String) {
        if isMicOn(id) { micEnabled = false } else { selectedMicID = id; micEnabled = true }
    }

    func toggleCamera() {
        cameraEnabled.toggle()
        if cameraEnabled, selectedCameraID == nil { selectedCameraID = cameras.first?.id }
        guard state == .recording else { return }
        if cameraEnabled {
            let diameter = cameraBubbleDiameter()
            cameraPreview.show(deviceID: selectedCameraID, corner: settings.bubbleCorner, diameter: diameter)
        } else {
            cameraPreview.hide()
        }
    }

    func toggleMic() {
        micEnabled.toggle()
        if micEnabled, selectedMicID == nil { selectedMicID = microphones.first?.id }
    }

    // MARK: - Recording Control

    func toggleRecording() {
        if isRecording {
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
            self.selectedRegion = selection.rect
            self.selectedRegionDisplayID = selection.displayID
            self.sourceKind = .region
            self.syncRegionIndicator()
        }
    }

    func clearRegion() {
        selectedRegion = nil
        selectedRegionDisplayID = nil
        regionSelector.clearIndicator()
        if sourceKind == .region { sourceKind = .display }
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
        guard let source = CaptureSourceResolver.resolve(
            kind: sourceKind, displayID: selectedDisplayID, windowID: selectedWindowID,
            appBundleID: selectedAppBundleID, region: selectedRegion, regionDisplayID: selectedRegionDisplayID
        ) else { showError(L.selectSourceFirst); return }

        if let missing = await PermissionsService.ensure(camera: cameraEnabled, microphone: micEnabled) {
            permissionMissing = missing
            showError(L.permissionRequired(for: PermissionsService.label(missing)), autoClear: false)
            return
        }
        permissionMissing = nil; justFinished = false; diskWarningBytes = nil; paused = false

        if cameraEnabled {
            cameraPreview.show(deviceID: selectedCameraID, corner: settings.bubbleCorner,
                               diameter: cameraBubbleDiameter())
        }
        let config = RecordingConfig(
            source: source, fps: settings.fps, codec: settings.codec, quality: settings.quality,
            resolution: settings.resolution, showsCursor: true, outputDirectory: settings.outputDirectory,
            camera: nil, cameraBubble: settings.bubbleLayout,
            microphone: micEnabled ? microphones.first(where: { $0.id == selectedMicID }) : nil,
            captureSystemAudio: systemAudioEnabled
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

    private func endOverlays() {
        cameraPreview.hide(); annotation.hide(); annotating = false; paused = false
    }

    private func syncRegionIndicator() {
        let recording: Bool
        switch state {
        case .recording, .preparing, .stopping: recording = true
        default: recording = false
        }
        if sourceKind == .region, let rect = selectedRegion, let id = selectedRegionDisplayID, !recording {
            regionSelector.showIndicator(.init(displayID: id, rect: rect)) { [weak self] sel in
                self?.selectedRegion = sel.rect; self?.selectedRegionDisplayID = sel.displayID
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
