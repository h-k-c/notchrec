import AppKit
import Combine
import Foundation
import RecorderEngine

// Writes recording state to a shared JSON file that VideoLoomPlugin reads,
// and watches a command file for actions the user triggers from the island.
@MainActor
final class IslandBridge {
    static let shared = IslandBridge()

    var onDismiss: (() -> Void)?
    var onCommand: ((String) -> Void)?

    private let stateFile: URL
    private let commandFile: URL
    private var commandSource: DispatchSourceFileSystemObject?
    private var cancellables = Set<AnyCancellable>()
    private weak var boundModel: RecorderViewModel?
    private var pendingIdleWork: DispatchWorkItem?

    private init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("com.videoloom")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        stateFile = dir.appendingPathComponent("island-state.json")
        commandFile = dir.appendingPathComponent("island-command.json")
    }

    // MARK: - Binding

    func bind(to model: RecorderViewModel) {
        boundModel = model
        // Write initial state immediately so the plugin has something on first read.
        writeRecordingState(
            state: model.state,
            paused: model.paused,
            elapsed: model.elapsed,
            micEnabled: model.deviceConfig.micEnabled,
            cameraEnabled: model.deviceConfig.cameraEnabled,
            annotating: model.annotating,
            sourceKind: model.sourceSelection.kind
        )

        // Observe all state that affects the island display.
        Publishers.CombineLatest4(
            model.$state,
            model.$paused,
            model.$deviceConfig,
            model.$annotating
        )
        .receive(on: RunLoop.main)
        .sink { [weak self, weak model] state, paused, deviceConfig, annotating in
            guard let self, let model else { return }
            self.writeRecordingState(
                state: state,
                paused: paused,
                elapsed: model.elapsed,
                micEnabled: deviceConfig.micEnabled,
                cameraEnabled: deviceConfig.cameraEnabled,
                annotating: annotating,
                sourceKind: model.sourceSelection.kind
            )
        }
        .store(in: &cancellables)

        // Finished state — write file path info.
        Publishers.CombineLatest(model.$justFinished, model.$lastOutput)
            .receive(on: RunLoop.main)
            .sink { [weak self] justFinished, url in
                guard justFinished, let url else { return }
                self?.writeFinished(url: url)
            }
            .store(in: &cancellables)

        // Screenshot capture — re-write the recording state so the new shotToken /
        // shotPath reach the island, which plays the shutter + thumbnail effect.
        model.$shotToken
            .receive(on: RunLoop.main)
            .sink { [weak self, weak model] token in
                guard let self, let model, token > 0 else { return }
                self.writeRecordingState(
                    state: model.state,
                    paused: model.paused,
                    elapsed: model.elapsed,
                    micEnabled: model.deviceConfig.micEnabled,
                    cameraEnabled: model.deviceConfig.cameraEnabled,
                    annotating: model.annotating,
                    sourceKind: model.sourceSelection.kind
                )
            }
            .store(in: &cancellables)
    }

    // MARK: - State writing

    private func writeRecordingState(
        state: RecorderState,
        paused: Bool,
        elapsed: TimeInterval,
        micEnabled: Bool,
        cameraEnabled: Bool,
        annotating: Bool,
        sourceKind: SourceKind
    ) {
        // The engine is the source of truth for elapsed time: it FREEZES `elapsed`
        // while paused and resumes from the same value. So we never track pause
        // durations ourselves — when running we hand the plugin a virtual start
        // time (`now - elapsed`) to tick from; when paused we send the frozen
        // elapsed for a static display.
        let stateStr: String
        var startedAt: Double?
        var pausedElapsed: Double?
        let now = Date().timeIntervalSince1970

        switch state {
        case .recording:
            if paused {
                stateStr = "paused"
                pausedElapsed = elapsed
            } else {
                stateStr = "recording"
                startedAt = now - elapsed
            }
        case .preparing:
            // New recording starting — elapsed hasn't reset to 0 yet (the engine
            // emits .finished asynchronously), so always anchor from now.
            stateStr = "recording"
            startedAt = now
        case .stopping:
            stateStr = "recording"
            startedAt = now - elapsed
        default:
            // The engine emits `.idle` immediately before `.finished` on stop, so a
            // naive idle write would tear the island down a moment before the
            // finished panel arrives. Delay it: a `writeFinished` (or any non-idle
            // write) within the window cancels this pending idle.
            scheduleIdleWrite()
            return
        }
        pendingIdleWork?.cancel()
        pendingIdleWork = nil

        let sourceStr: String
        switch sourceKind {
        case .display: sourceStr = "display"
        case .window: sourceStr = "window"
        case .application: sourceStr = "application"
        case .region: sourceStr = "region"
        }

        var dict: [String: Any] = [
            "state": stateStr,
            "micEnabled": micEnabled,
            "cameraEnabled": cameraEnabled,
            "annotating": annotating,
            "sourceKind": sourceStr
        ]
        if let t = startedAt { dict["startedAt"] = t }
        if let e = pausedElapsed { dict["elapsed"] = e }
        if let model = boundModel, model.shotToken > 0 {
            dict["shotToken"] = model.shotToken
            if let url = model.lastShotURL { dict["shotPath"] = url.path }
        }
        writeState(dict)
    }

    private func writeFinished(url: URL) {
        pendingIdleWork?.cancel()
        pendingIdleWork = nil
        writeState([
            "state": "finished",
            "fileName": url.lastPathComponent as Any,
            "fileURL": url.absoluteString as Any
        ])
    }

    // MARK: - Public Imperative Writes

    func writeIdle() {
        pendingIdleWork?.cancel()
        pendingIdleWork = nil
        writeState(["state": "idle"])
    }

    /// Defer the idle write so a `writeFinished` (or any non-idle state update)
    /// arriving within the window can cancel it. The engine emits `.idle` immediately
    /// before `.finished` on stop — without this delay the island would tear down a
    /// frame before the finished panel arrives, causing a visible flash.
    private func scheduleIdleWrite() {
        pendingIdleWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.writeState(["state": "idle"])
        }
        pendingIdleWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    private func writeState(_ dict: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: dict) else { return }
        try? data.write(to: stateFile)
    }

    // MARK: - Command watching

    func startWatchingCommands() {
        if !FileManager.default.fileExists(atPath: commandFile.path) {
            FileManager.default.createFile(atPath: commandFile.path, contents: nil)
        }
        let fd = open(commandFile.path, O_EVTONLY)
        guard fd >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: .write,
            queue: .main
        )
        source.setEventHandler { [weak self] in self?.handleCommand() }
        source.setCancelHandler { close(fd) }
        source.resume()
        commandSource = source
    }

    private func handleCommand() {
        guard let data = try? Data(contentsOf: commandFile),
              !data.isEmpty,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let command = json["command"] as? String else { return }

        // Clear so we don't re-process on next write event.
        try? Data().write(to: commandFile)

        onCommand?(command)
    }

}
