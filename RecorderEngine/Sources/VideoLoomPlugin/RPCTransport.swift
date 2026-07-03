// VideoLoom Plugin — JSON-RPC transport (stdout write + stderr log)
import Foundation

private let outputQueue = DispatchQueue(label: "com.videoloom.plugin.output")

// Per-message send logs are noisy (2/sec while recording); opt in explicitly.
private let verboseLogging = ProcessInfo.processInfo.environment["VIDEOLOOM_PLUGIN_VERBOSE"] == "1"

// stderr is a 16 KB pipe owned by the island app. If the island ever stops
// draining it, a blocking write here would freeze the main thread once the
// pipe fills — and the island would silently stop receiving state forever.
// Non-blocking mode drops log lines instead of the whole plugin.
private let stderrNonBlocking: Bool = {
    let flags = fcntl(2, F_GETFL, 0)
    return fcntl(2, F_SETFL, flags | O_NONBLOCK) == 0
}()

func pluginLog(_ msg: String) {
    _ = stderrNonBlocking
    var s = "[VideoLoomPlugin] \(msg)\n"
    s.withUTF8 { ptr in
        _ = write(2, ptr.baseAddress!, ptr.count)
    }
}

func sendJSON(_ dict: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: dict) else { return }
    if verboseLogging {
        pluginLog("send: \(dict["method"] as? String ?? "response")")
    }
    outputQueue.async {
        var line = data
        line.append(UInt8(ascii: "\n"))
        FileHandle.standardOutput.write(line)
    }
}
