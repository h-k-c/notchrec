import Foundation
import RecorderEngine

// P1 validation harness:
//   swift run recordtest [seconds] [outputDir]
// Records the main display for N seconds (default 5) to an .mp4, then prints
// the file path. Requires Screen Recording permission for the running terminal.

let arguments = CommandLine.arguments
let seconds = Double(arguments.count > 1 ? arguments[1] : "") ?? 5.0
let outputDir: URL = {
    if arguments.count > 2 {
        return URL(fileURLWithPath: arguments[2], isDirectory: true)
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

    let config = RecordingConfig(
        source: .mainDisplay,
        fps: 30,
        codec: .h264,
        resolution: .native,
        showsCursor: true,
        outputDirectory: outputDir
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
