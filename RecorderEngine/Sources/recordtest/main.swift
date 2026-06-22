import AppKit
import CoreGraphics
import Foundation
import RecorderEngine

// Window / application capture builds a per-window CGS filter, which aborts with
// `CGS_REQUIRE_INIT` unless the process has a window-server connection. A bare
// SwiftPM tool has none; touching `NSApplication.shared` establishes it so this
// harness can validate window/app capture (the real app gets this for free).
_ = NSApplication.shared

// P1–P4 validation harness:
//   swift run recordtest [seconds] [outputDir] [flags]
// Flags:
//   --camera            burn the default camera in as a bottom-right bubble (P2)
//   --mic               record the default microphone as an AAC track (P3)
//   --sysaudio          record system/desktop audio as an AAC track (P3)
//   --list              print capturable windows + apps, then exit (P4)
//   --window <id>       capture a single window by id (see --list) (P4)
//   --app <bundleID>    capture all windows of an app (P4)
//   --region x,y,w,h    capture a sub-rect of the main display, in points (P4)
//   --fps <n>           target frame rate (default 30)
//   --scale <0..1>      scale output relative to native (default native)
// Requires Screen Recording (and Camera/Microphone) permission for the terminal.

let arguments = CommandLine.arguments
let positional = arguments.dropFirst().filter { !$0.hasPrefix("--") }
let useCamera = arguments.contains("--camera")
let useMic = arguments.contains("--mic")
let useSystemAudio = arguments.contains("--sysaudio")
let listSources = arguments.contains("--list")

/// Value following a `--flag`, or nil if absent.
func flagValue(_ name: String) -> String? {
    guard let i = arguments.firstIndex(of: name), i + 1 < arguments.count else { return nil }
    return arguments[i + 1]
}

let seconds = Double(positional.first ?? "") ?? 5.0
let outputDir: URL = {
    if positional.count > 1 {
        return URL(fileURLWithPath: positional[1], isDirectory: true)
    }
    return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
}()

/// Resolve the capture source from flags, defaulting to the main display.
func resolveSource(using engine: RecorderEngine) async -> CaptureSource {
    if let idString = flagValue("--window"), let id = UInt32(idString) {
        return .window(windowID: id)
    }
    if let bundleID = flagValue("--app") {
        return .application(bundleID: bundleID)
    }
    if let spec = flagValue("--region") {
        let parts = spec.split(separator: ",").compactMap { Double($0) }
        if parts.count == 4 {
            let rect = CGRect(x: parts[0], y: parts[1], width: parts[2], height: parts[3])
            return .region(displayID: CGMainDisplayID(), rect: rect)
        }
        print("⚠️ --region expects x,y,w,h; falling back to main display")
    }
    return .mainDisplay
}

/// Print capturable windows + apps, then return.
func printSources(_ engine: RecorderEngine) async {
    do {
        let windows = try await engine.availableWindows()
        print("Windows (\(windows.count)):")
        for w in windows.prefix(40) {
            let title = w.title.isEmpty ? "—" : w.title
            let size = "\(Int(w.frame.width))×\(Int(w.frame.height))"
            print("  [\(w.id)] \(w.appName): \(title)  (\(size))")
        }
        let apps = try await engine.availableApplications()
        print("\nApplications (\(apps.count)):")
        for a in apps {
            print("  \(a.id)  —  \(a.name) (\(a.windowCount) window(s))")
        }
    } catch {
        print("Failed to enumerate sources: \(error)")
    }
}

@MainActor
func run() async {
    let engine = RecorderEngine()

    if listSources {
        await printSources(engine)
        return
    }

    // Observe events on a background task.
    let eventTask = Task {
        for await event in await engine.events() {
            switch event {
            case .stateChanged(let state):
                FileHandle.standardError.write(Data("• state: \(state)\n".utf8))
            case .durationUpdated(let elapsed):
                let line = String(format: "\r● recording %.1fs", elapsed)
                FileHandle.standardError.write(Data(line.utf8))
            case .finished(let url):
                FileHandle.standardError.write(Data("\n✓ finished: \(url.path)\n".utf8))
            case .failed(let message):
                FileHandle.standardError.write(Data("\n✗ failed: \(message)\n".utf8))
            case .lowDiskSpace(let bytesFree):
                let mb = bytesFree / 1_000_000
                FileHandle.standardError.write(Data("\n⚠️ low disk: \(mb) MB free\n".utf8))
            }
        }
    }

    var selectedCamera: DeviceInfo?
    if useCamera {
        selectedCamera = engine.availableCameras().first
        if let cam = selectedCamera {
            print("Camera bubble: \(cam.name)")
        } else {
            print("⚠️ --camera requested but no camera found; recording screen only")
        }
    }

    var selectedMic: DeviceInfo?
    if useMic {
        selectedMic = engine.availableMicrophones().first
        if let mic = selectedMic {
            print("Microphone: \(mic.name)")
        } else {
            print("⚠️ --mic requested but no microphone found; recording without mic")
        }
    }

    if useSystemAudio {
        print("System audio: capturing desktop audio")
    }

    let source = await resolveSource(using: engine)
    let fps = flagValue("--fps").flatMap { Int($0) } ?? 30
    let resolution: ResolutionPolicy = {
        if let f = flagValue("--scale").flatMap({ Double($0) }) { return .scale(f) }
        return .native
    }()

    let config = RecordingConfig(
        source: source,
        fps: fps,
        codec: .h264,
        resolution: resolution,
        showsCursor: true,
        outputDirectory: outputDir,
        camera: selectedCamera,
        cameraBubble: BubbleLayout(corner: .bottomRight, diameterRatio: 0.18, marginRatio: 0.03),
        microphone: selectedMic,
        captureSystemAudio: useSystemAudio
    )

    let testPause = arguments.contains("--pause")

    do {
        print("Recording \(source) for \(seconds)s → \(outputDir.path)")
        try await engine.start(config)
        if testPause {
            // Record half, pause ~1.5s, resume, record the rest — exercises the
            // PTS-offset pause path end to end.
            try await Task.sleep(nanoseconds: UInt64(seconds / 2 * 1_000_000_000))
            print("\n⏸ pause")
            await engine.pause()
            try await Task.sleep(nanoseconds: 1_500_000_000)
            print("▶︎ resume")
            await engine.resume()
            try await Task.sleep(nanoseconds: UInt64(seconds / 2 * 1_000_000_000))
        } else {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        }
        let url = try await engine.stop()
        print("\nOutput: \(url.path)")

        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        if let size = attrs?[.size] as? Int {
            print("Size: \(size) bytes")
        }
    } catch {
        print("\nError: \(error)")
        eventTask.cancel()
        exit(1)
    }

    eventTask.cancel()
}

await run()
