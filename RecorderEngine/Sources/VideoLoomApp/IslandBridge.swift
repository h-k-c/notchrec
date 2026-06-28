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
            micEnabled: model.micEnabled,
            cameraEnabled: model.cameraEnabled,
            annotating: model.annotating,
            sourceKind: model.sourceKind
        )

        // Observe all state that affects the island display.
        Publishers.CombineLatest4(
            model.$state,
            model.$paused,
            model.$micEnabled,
            model.$annotating
        )
        .combineLatest(model.$cameraEnabled)
        .receive(on: RunLoop.main)
        .sink { [weak self, weak model] combined, cameraEnabled in
            guard let self, let model else { return }
            let (state, paused, micEnabled, annotating) = combined
            self.writeRecordingState(
                state: state,
                paused: paused,
                elapsed: model.elapsed,
                micEnabled: micEnabled,
                cameraEnabled: cameraEnabled,
                annotating: annotating,
                sourceKind: model.sourceKind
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
                    micEnabled: model.micEnabled,
                    cameraEnabled: model.cameraEnabled,
                    annotating: model.annotating,
                    sourceKind: model.sourceKind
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

        AppDelegate.shared?.executeIslandCommand(command)
    }

    // MARK: - Plugin installation

    /// Returns true if the installed plugin was built from the same source binary.
    /// We record the source binary's size+mtime in a sidecar file next to the
    /// installed binary, and skip the copy when they match. This avoids comparing
    /// file content (which differs due to different signatures) and prevents
    /// unnecessary plugin restarts on every launch.
    private func pluginUpToDate(src: URL, dstDir: URL) -> Bool {
        let sidecar = dstDir.appendingPathComponent(".plugin-stamp")
        guard
            let attrs = try? FileManager.default.attributesOfItem(atPath: src.path),
            let mtime = attrs[.modificationDate] as? Date,
            let size  = attrs[.size] as? Int,
            let stamp = try? String(contentsOf: sidecar, encoding: .utf8)
        else { return false }
        return stamp == "\(size)-\(mtime.timeIntervalSince1970)"
    }

    private func writePluginStamp(src: URL, dstDir: URL) {
        guard
            let attrs = try? FileManager.default.attributesOfItem(atPath: src.path),
            let mtime = attrs[.modificationDate] as? Date,
            let size  = attrs[.size] as? Int
        else { return }
        let stamp = "\(size)-\(mtime.timeIntervalSince1970)"
        try? stamp.write(to: dstDir.appendingPathComponent(".plugin-stamp"),
                         atomically: true, encoding: .utf8)
    }

    func installPlugin() {
        let pluginsDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Auralink/Plugins")
        try? FileManager.default.createDirectory(at: pluginsDir, withIntermediateDirectories: true)

        let bundleDir = pluginsDir.appendingPathComponent("com.videoloom.recorder.pingplugin")
        let contentsDir = bundleDir.appendingPathComponent("Contents")
        try? FileManager.default.createDirectory(at: contentsDir, withIntermediateDirectories: true)

        let manifest = """
        {
          "id": "com.videoloom.recorder",
          "name": "VideoLoom",
          "version": "1.0.0",
          "protocolVersion": "2.0",
          "author": "VideoLoom",
          "category": "tools",
          "executable": "VideoLoomPlugin",
          "slots": ["compact", "expanded"],
          "runMode": "always",
          "description": "录屏控制器",
          "icon": { "sfSymbol": "record.circle.fill", "color": "#FF3B30" }
        }
        """
        try? manifest.data(using: .utf8)?.write(
            to: contentsDir.appendingPathComponent("manifest.json"),
            options: .atomic
        )

        // Copy plugin binary from the same directory as VideoLoomApp.
        let execSrc = URL(fileURLWithPath: CommandLine.arguments[0])
            .deletingLastPathComponent()
            .appendingPathComponent("VideoLoomPlugin")
        guard FileManager.default.isExecutableFile(atPath: execSrc.path) else { return }

        let execDst = bundleDir.appendingPathComponent("VideoLoomPlugin")

        // Skip copy if the installed plugin came from the same source build.
        // Replacing unnecessarily causes Auralink to restart the plugin process,
        // which tears down the kqueue watch and causes the island to miss events.
        if pluginUpToDate(src: execSrc, dstDir: bundleDir) { return }

        try? FileManager.default.removeItem(at: execDst)
        try? FileManager.default.copyItem(at: execSrc, to: execDst)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: execDst.path)

        // Record stamp before signing (sign happens async).
        writePluginStamp(src: execSrc, dstDir: bundleDir)

        // Re-sign with the same developer identity used for the main app.
        DispatchQueue.global(qos: .utility).async {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
            // Sign with the local developer identity. Replace with your own
            // certificate fingerprint or use "-" for ad-hoc signing in CI.
            let identity = ProcessInfo.processInfo.environment["VIDEOLOOM_SIGN_IDENTITY"] ?? "-"
            proc.arguments = [
                "--force", "--options", "runtime",
                "--sign", identity,
                "--timestamp=none", execDst.path
            ]
            try? proc.run()
            proc.waitUntilExit()
        }
    }
}
