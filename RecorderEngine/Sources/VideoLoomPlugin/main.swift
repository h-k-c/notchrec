// VideoLoom AuraLink plugin.
// Spawned by AuraLink, communicates via JSON-RPC on stdin/stdout.
// Watches ~/Library/Application Support/com.videoloom/island-state.json
// for state changes written by the main VideoLoom app.
// Writes action commands to island-command.json for VideoLoom to execute.

import Foundation

// MARK: - Shared paths

private let appSupport = FileManager.default.urls(
    for: .applicationSupportDirectory, in: .userDomainMask
)[0].appendingPathComponent("com.videoloom")
private let stateFile = appSupport.appendingPathComponent("island-state.json")
private let commandFile = appSupport.appendingPathComponent("island-command.json")

// MARK: - JSON-RPC output (serial queue to avoid interleaving)

private let outputQueue = DispatchQueue(label: "com.videoloom.plugin.output")

private func log(_ msg: String) {
    var s = "[VideoLoomPlugin] \(msg)\n"
    s.withUTF8 { ptr in
        _ = write(2, ptr.baseAddress!, ptr.count)
    }
}

private func sendJSON(_ dict: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: dict) else { return }
    let method = dict["method"] as? String ?? "response"
    log("send: \(method)")
    outputQueue.async {
        var line = data
        line.append(UInt8(ascii: "\n"))
        FileHandle.standardOutput.write(line)
    }
}

// MARK: - State

private struct IslandState {
    var state: String = "idle"      // "idle" | "recording" | "paused" | "finished"
    var startedAt: Double?
    var micEnabled: Bool = false
    var cameraEnabled: Bool = false
    var annotating: Bool = false
    var sourceKind: String = "display"
    var fileName: String?
    var fileURL: String?
    var shotToken: Int = 0
    var shotPath: String?
}

private var current = IslandState()
private var displayTimer: DispatchSourceTimer?
private var hasAutoPresented = false
private var recordingStartedAt: Double = 0
private var pausedElapsed: Double?

// MARK: - Formatting

private func formatElapsed(_ seconds: Double) -> String {
    let total = max(0, Int(seconds))
    let m = total / 60, s = total % 60
    // Compact slot truncates labels to 4 chars when an icon is present.
    // Use "M:SS" (≤4 chars) for <10 min; "MM:SS" for ≥10 min (icon dropped).
    if m < 10 {
        return String(format: "%d:%02d", m, s)
    }
    return String(format: "%02d:%02d", m, s)
}

// MARK: - Compact update

private func sendCompact(elapsed: Double? = nil) {
    switch current.state {
    case "recording":
        let e = elapsed ?? elapsedNow()
        let label = formatElapsed(e)
        var content: [String: Any] = ["label": label, "tint": "red"]
        if label.count <= 4 {
            content["icon"] = ["type": "sf", "name": "record.circle.fill"]
        }
        sendJSON([
            "jsonrpc": "2.0", "method": "island/compact",
            "params": ["position": "right", "content": content]
        ])
    case "paused":
        let e = elapsed ?? elapsedNow()
        let label = formatElapsed(e)
        var content: [String: Any] = ["label": label, "tint": "yellow"]
        if label.count <= 4 {
            content["icon"] = ["type": "sf", "name": "pause.circle.fill"]
        }
        sendJSON([
            "jsonrpc": "2.0", "method": "island/compact",
            "params": ["position": "right", "content": content]
        ])
    default:
        sendJSON([
            "jsonrpc": "2.0", "method": "island/compact",
            "params": ["position": "right", "content": [:] as [String: Any]]
        ])
    }
}

// MARK: - Expanded update

private func sendExpanded(elapsed: Double? = nil, autoPresent: Bool = false) {
    switch current.state {
    case "recording", "paused":
        let e = elapsed ?? elapsedNow()
        let isPaused = current.state == "paused"
        // For the recording state, pass startedAt so the island renders a live
        // SwiftUI timer locally. This keeps the stat section identical on every
        // periodic re-send → no SwiftUI re-layout → buttons always hittable.
        // For paused, startedAt is omitted and the frozen value string is shown.
        var statSection: [String: Any] = [
            "type": "stat",
            "label": isPaused ? "已暂停" : "录制中",
            "value": formatElapsed(e),
            "icon": ["type": "sf", "name": isPaused ? "pause.circle.fill" : "record.circle.fill"],
            "tint": isPaused ? "yellow" : "red"
        ]
        if !isPaused { statSection["startedAt"] = recordingStartedAt }
        let sections: [[String: Any]] = [
            statSection,
            [
                "type": "actionToggle",
                "label": isPaused ? "继续" : "暂停",
                "active": isPaused,
                "actionId": "togglePause"
            ],
            [
                "type": "actionToggle",
                "label": "麦克风",
                "active": current.micEnabled,
                "actionId": "toggleMic"
            ],
            [
                "type": "actionToggle",
                "label": "摄像头",
                "active": current.cameraEnabled,
                "actionId": "toggleCamera"
            ],
            [
                "type": "actionToggle",
                "label": "画笔",
                "active": current.annotating,
                "actionId": "toggleAnnotate"
            ],
            [
                "type": "button",
                "label": "截屏",
                "actionId": "screenshot"
            ],
            [
                "type": "button",
                "label": "停止录制",
                "actionId": "stop",
                "style": "destructive"
            ]
        ]
        var params: [String: Any] = ["sections": sections]
        if autoPresent { params["autoPresent"] = true }
        if current.shotToken > 0 {
            params["shotToken"] = current.shotToken
            if let p = current.shotPath { params["shotPath"] = p }
        }
        sendJSON(["jsonrpc": "2.0", "method": "island/expanded", "params": params])

        if autoPresent {
            sendJSON(["jsonrpc": "2.0", "method": "island/autoPresent"])
        }

    case "finished":
        let sections: [[String: Any]] = [
            [
                "type": "stat",
                "label": "已保存",
                "value": "✓",
                "tint": "green"
            ],
            [
                "type": "text",
                "content": current.fileName ?? "recording.mp4",
                "style": "caption"
            ],
            [
                "type": "button",
                "label": "在 Finder 中显示",
                "actionId": "revealFile"
            ],
            [
                "type": "button",
                "label": "完成",
                "actionId": "dismiss"
            ]
        ]
        sendJSON(["jsonrpc": "2.0", "method": "island/expanded", "params": ["sections": sections]])
        // Always surface the saved result in the island, even if the notch had
        // closed — so the user never has to click to reveal it.
        sendJSON(["jsonrpc": "2.0", "method": "island/autoPresent"])

    default:
        sendJSON([
            "jsonrpc": "2.0", "method": "island/expanded",
            "params": ["sections": [] as [[String: Any]]]
        ])
    }
}

// MARK: - Timer

private func elapsedNow() -> Double {
    recordingStartedAt > 0 ? Date().timeIntervalSince1970 - recordingStartedAt : 0
}

private func startTimer() {
    stopTimer()
    let t = DispatchSource.makeTimerSource(queue: .main)
    t.schedule(deadline: .now() + 1, repeating: 1.0)
    t.setEventHandler {
        // While paused we keep ticking (with the frozen time) on purpose: the
        // island panel relies on these periodic re-sends to stay correctly
        // measured/laid out. If we stopped, a stale layout from the pause moment
        // could leave the panel's controls outside the hit-test region.
        let e = current.state == "paused" ? (pausedElapsed ?? elapsedNow()) : elapsedNow()
        sendCompact(elapsed: e)
        sendExpanded(elapsed: e)
    }
    t.resume()
    displayTimer = t
}

private func stopTimer() {
    displayTimer?.cancel()
    displayTimer = nil
}

// MARK: - State file handling

private func applyState(_ dict: [String: Any]) {
    let newStateStr = dict["state"] as? String ?? "idle"
    let prevState = current.state

    current.state = newStateStr
    current.micEnabled = dict["micEnabled"] as? Bool ?? false
    current.cameraEnabled = dict["cameraEnabled"] as? Bool ?? false
    current.annotating = dict["annotating"] as? Bool ?? false
    current.sourceKind = dict["sourceKind"] as? String ?? "display"
    current.fileName = dict["fileName"] as? String
    current.fileURL = dict["fileURL"] as? String
    current.shotToken = dict["shotToken"] as? Int ?? current.shotToken
    current.shotPath = dict["shotPath"] as? String ?? current.shotPath

    switch newStateStr {
    case "recording":
        let isNewRecording = prevState != "recording"
        // The app hands us a virtual start time (now - elapsed) that already
        // accounts for any paused gaps; adopt it whenever present so the timer
        // resumes from the correct value after a pause.
        if let s = dict["startedAt"] as? Double {
            recordingStartedAt = s
        } else if isNewRecording {
            recordingStartedAt = Date().timeIntervalSince1970
        }
        pausedElapsed = nil
        let e = elapsedNow()
        let shouldAutoPresent = !hasAutoPresented || prevState == "idle" || prevState == "finished"
        if shouldAutoPresent { hasAutoPresented = true }
        sendCompact(elapsed: e)
        sendExpanded(elapsed: e, autoPresent: shouldAutoPresent)
        if isNewRecording { startTimer() }

    case "paused":
        // Use the engine's frozen elapsed for a static display. Keep the timer
        // running (it now sends the frozen value) so the panel stays measured.
        let e = dict["elapsed"] as? Double ?? elapsedNow()
        pausedElapsed = e
        sendCompact(elapsed: e)
        sendExpanded(elapsed: e)
        if displayTimer == nil { startTimer() }

    case "finished":
        stopTimer()
        hasAutoPresented = false
        sendCompact()
        sendExpanded()

    default: // idle
        stopTimer()
        hasAutoPresented = false
        recordingStartedAt = 0
        sendCompact()
        sendExpanded()
    }
}

private func readStateFile() {
    log("readStateFile called")
    guard let data = try? Data(contentsOf: stateFile), !data.isEmpty,
          let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { log("readStateFile: empty or invalid"); return }
    log("readStateFile: state=\(dict["state"] ?? "?")")
    applyState(dict)
}

private func watchStateFile() {
    try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
    if !FileManager.default.fileExists(atPath: stateFile.path) {
        FileManager.default.createFile(atPath: stateFile.path, contents: nil)
    }
    let fd = open(stateFile.path, O_EVTONLY)
    guard fd >= 0 else { log("watchStateFile: open failed"); return }
    log("watchStateFile: fd=\(fd) path=\(stateFile.path)")

    let source = DispatchSource.makeFileSystemObjectSource(
        fileDescriptor: fd,
        eventMask: [.write, .extend, .rename, .delete],
        queue: .main
    )
    source.setEventHandler {
        let data = source.data
        log("kqueue event fired, flags=\(data)")
        readStateFile()
        // If the file was deleted/renamed (atomic write), re-watch the new inode.
        if data.contains(.delete) || data.contains(.rename) {
            source.cancel()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                watchStateFile()
            }
        }
    }
    source.setCancelHandler { close(fd) }
    source.resume()

    readStateFile()
}

// MARK: - Command file writing

private func writeCommand(_ command: String) {
    let dict: [String: Any] = ["command": command]
    guard let data = try? JSONSerialization.data(withJSONObject: dict) else { return }
    try? data.write(to: commandFile)
}

// MARK: - stdin reading (background thread)

private func handleMessage(_ msg: [String: Any]) {
    guard let method = msg["method"] as? String else { return }
    switch method {
    case "initialize":
        let id = msg["id"] ?? 1
        sendJSON(["jsonrpc": "2.0", "id": id, "result": ["name": "VideoLoom", "ready": true]])
        sendCompact()

    case "action":
        if let params = msg["params"] as? [String: Any],
           let actionId = params["actionId"] as? String {
            writeCommand(actionId)
        }

    case "shutdown":
        stopTimer()
        exit(0)

    default:
        break
    }
}

// MARK: - Entry point

watchStateFile()

// Read stdin on a background thread so DispatchSources keep firing on main.
Thread.detachNewThread {
    while true {
        guard let line = readLine(strippingNewline: true),
              !line.isEmpty,
              let data = line.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { continue }
        DispatchQueue.main.async { handleMessage(json) }
    }
}

RunLoop.main.run()
