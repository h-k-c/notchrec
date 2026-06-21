import Foundation
import RecorderEngine

// P1/P2 validation harness:
//   swift run recordtest [seconds] [outputDir] [--camera]
// Records the main display for N seconds (default 5) to an .mp4, then prints
// the file path. With --camera, burns the default camera in as a bottom-right
// circular bubble (P2). Requires Screen Recording (and Camera) permission for
// the running terminal.

let arguments = CommandLine.arguments
let positional = arguments.dropFirst().filter { !$0.hasPrefix("--") }
let useCamera = arguments.contains("--camera")
let useMic = arguments.contains("--mic")
let useSystemAudio = arguments.contains("--sysaudio")
let seconds = Double(positional.first ?? "") ?? 5.0
let outputDir: URL = {
    if positional.count > 1 {
        return URL(fileURLWithPath: positional[1], isDirectory: true)
    }
    return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
}()

@MainActor
func run() async {
    let engine = RecorderEngine()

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

    let config = RecordingConfig(
        source: .mainDisplay,
        fps: 30,
        codec: .h264,
        resolution: .native,
        showsCursor: true,
        outputDirectory: outputDir,
        camera: selectedCamera,
        cameraBubble: BubbleLayout(corner: .bottomRight, diameterRatio: 0.18, marginRatio: 0.03),
        microphone: selectedMic,
        captureSystemAudio: useSystemAudio
    )

    do {
        print("Recording main display for \(seconds)s → \(outputDir.path)")
        try await engine.start(config)
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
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
