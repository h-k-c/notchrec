// VideoLoom Plugin — compact and expanded island rendering
import Foundation

// MARK: - Formatting

func formatElapsed(_ seconds: Double) -> String {
    let total = max(0, Int(seconds))
    let m = total / 60, s = total % 60
    // Compact slot truncates labels to 4 chars when an icon is present.
    // Use "M:SS" (≤4 chars) for <10 min; "MM:SS" for ≥10 min (icon dropped).
    if m < 10 {
        return String(format: "%d:%02d", m, s)
    }
    return String(format: "%02d:%02d", m, s)
}

// MARK: - Compact

func sendCompact(state: IslandState, elapsed: Double) {
    switch state.state {
    case "recording":
        let label = formatElapsed(elapsed)
        var content: [String: Any] = ["label": label, "tint": "red"]
        if label.count <= 4 {
            content["icon"] = ["type": "sf", "name": "record.circle.fill"]
        }
        sendJSON([
            "jsonrpc": "2.0", "method": RPCMethod.islandCompact,
            "params": ["position": "right", "content": content]
        ])
    case "paused":
        let label = formatElapsed(elapsed)
        var content: [String: Any] = ["label": label, "tint": "yellow"]
        if label.count <= 4 {
            content["icon"] = ["type": "sf", "name": "pause.circle.fill"]
        }
        sendJSON([
            "jsonrpc": "2.0", "method": RPCMethod.islandCompact,
            "params": ["position": "right", "content": content]
        ])
    default:
        sendJSON([
            "jsonrpc": "2.0", "method": RPCMethod.islandCompact,
            "params": ["position": "right", "content": [:] as [String: Any]]
        ])
    }
}

// MARK: - Expanded

func sendExpanded(state: IslandState, elapsed: Double, recordingStartedAt: Double, autoPresent: Bool = false) {
    switch state.state {
    case "recording", "paused":
        let isPaused = state.state == "paused"
        // For the recording state, pass startedAt so the island renders a live
        // SwiftUI timer locally. This keeps the stat section identical on every
        // periodic re-send → no SwiftUI re-layout → buttons always hittable.
        // For paused, startedAt is omitted and the frozen value string is shown.
        var statSection: [String: Any] = [
            "type": "stat",
            "label": isPaused ? "已暂停" : "录制中",
            "value": formatElapsed(elapsed),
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
                "active": state.micEnabled,
                "actionId": "toggleMic"
            ],
            [
                "type": "actionToggle",
                "label": "摄像头",
                "active": state.cameraEnabled,
                "actionId": "toggleCamera"
            ],
            [
                "type": "actionToggle",
                "label": "画笔",
                "active": state.annotating,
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
        if state.shotToken > 0 {
            params["shotToken"] = state.shotToken
            if let p = state.shotPath { params["shotPath"] = p }
        }
        sendJSON(["jsonrpc": "2.0", "method": RPCMethod.islandExpanded, "params": params])

        if autoPresent {
            sendJSON(["jsonrpc": "2.0", "method": RPCMethod.islandAutoPresent])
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
                "content": state.fileName ?? "recording.mp4",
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
        sendJSON(["jsonrpc": "2.0", "method": RPCMethod.islandExpanded, "params": ["sections": sections]])
        // Always surface the saved result in the island, even if the notch had
        // closed — so the user never has to click to reveal it.
        sendJSON(["jsonrpc": "2.0", "method": RPCMethod.islandAutoPresent])

    default:
        sendJSON([
            "jsonrpc": "2.0", "method": RPCMethod.islandExpanded,
            "params": ["sections": [] as [[String: Any]]]
        ])
    }
}
