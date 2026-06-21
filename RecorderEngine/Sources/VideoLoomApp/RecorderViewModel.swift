import AVFoundation
import Combine
import CoreGraphics
import Foundation
import RecorderEngine

/// The capture-source families the menu-bar UI lets you pick between. Region
/// selection (drag a rectangle) is engine-supported but not yet surfaced here.
enum SourceKind: String, CaseIterable, Identifiable {
    case display
    case window
    case application

    var id: String { rawValue }
    var label: String {
        switch self {
        case .display: return "Entire Screen"
        case .window: return "Window"
        case .application: return "Application"
        }
    }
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

    // Available sources / devices (refreshed when the panel opens).
    @Published private(set) var displays: [DisplayInfo] = []
    @Published private(set) var windows: [WindowInfo] = []
    @Published private(set) var applications: [AppInfo] = []
    @Published private(set) var cameras: [DeviceInfo] = []
    @Published private(set) var microphones: [DeviceInfo] = []

    // User selections.
    @Published var sourceKind: SourceKind = .display
    @Published var selectedDisplayID: CGDirectDisplayID?
    @Published var selectedWindowID: CGWindowID?
    @Published var selectedAppBundleID: String?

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

    private let engine = RecorderEngine()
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
                    if case .error(let message) = newState {
                        self.errorMessage = message
                    } else if case .recording = newState {
                        self.errorMessage = nil
                    }
                case .durationUpdated(let seconds):
                    self.elapsed = seconds
                case .finished(let url):
                    self.lastOutput = url
                    self.elapsed = 0
                case .failed(let message):
                    self.errorMessage = message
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

    // MARK: - Control

    func toggleRecording() {
        Task { isRecording ? await stop() : await start() }
    }

    func start() async {
        guard let source = resolveSelectedSource() else {
            errorMessage = "Select something to capture first."
            return
        }
        let camera = cameraEnabled ? cameras.first(where: { $0.id == selectedCameraID }) : nil
        let microphone = micEnabled ? microphones.first(where: { $0.id == selectedMicID }) : nil

        let config = RecordingConfig(
            source: source,
            fps: settings.fps,
            codec: settings.codec,
            resolution: settings.resolution,
            showsCursor: true,
            outputDirectory: settings.outputDirectory,
            camera: camera,
            cameraBubble: settings.bubbleLayout,
            microphone: microphone,
            captureSystemAudio: systemAudioEnabled
        )

        do {
            errorMessage = nil
            try await engine.start(config)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func stop() async {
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
        }
    }
}
