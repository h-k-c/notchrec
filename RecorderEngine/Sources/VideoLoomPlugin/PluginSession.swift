// VideoLoom Plugin — main plugin session: state machine + RPC handler
import Foundation

final class PluginSession {

    // MARK: - Mutable state (all accessed on main queue)

    private var current = IslandState()
    private var displayTimer: DispatchSourceTimer?
    private var hasAutoPresented = false
    private var recordingStartedAt: Double = 0
    private var pausedElapsed: Double?

    // MARK: - Entry point

    func run() {
        watchStateFile { [weak self] in self?.readStateFile() }
        startStdinLoop()
        RunLoop.main.run()
    }

    // MARK: - Elapsed helper

    private func elapsedNow() -> Double {
        recordingStartedAt > 0 ? Date().timeIntervalSince1970 - recordingStartedAt : 0
    }

    // MARK: - Render helpers

    private func refreshCompact(elapsed: Double? = nil) {
        sendCompact(state: current, elapsed: elapsed ?? elapsedNow())
    }

    private func refreshExpanded(elapsed: Double? = nil, autoPresent: Bool = false) {
        sendExpanded(
            state: current,
            elapsed: elapsed ?? elapsedNow(),
            recordingStartedAt: recordingStartedAt,
            autoPresent: autoPresent
        )
    }

    // MARK: - Timer

    private func startTimer() {
        stopTimer()
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + 1, repeating: 1.0)
        t.setEventHandler { [weak self] in
            guard let self else { return }
            // While paused we keep ticking (with the frozen time) on purpose: the
            // island panel relies on these periodic re-sends to stay correctly
            // measured/laid out. If we stopped, a stale layout from the pause moment
            // could leave the panel's controls outside the hit-test region.
            let e = current.state == "paused" ? (pausedElapsed ?? elapsedNow()) : elapsedNow()
            refreshCompact(elapsed: e)
            refreshExpanded(elapsed: e)
        }
        t.resume()
        displayTimer = t
    }

    private func stopTimer() {
        displayTimer?.cancel()
        displayTimer = nil
    }

    // MARK: - State file

    private func readStateFile() {
        pluginLog("readStateFile called")
        guard let data = try? Data(contentsOf: PluginPaths.stateFile), !data.isEmpty,
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { pluginLog("readStateFile: empty or invalid"); return }
        pluginLog("readStateFile: state=\(dict["state"] ?? "?")")
        applyState(dict)
    }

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
            refreshCompact(elapsed: e)
            refreshExpanded(elapsed: e, autoPresent: shouldAutoPresent)
            if isNewRecording { startTimer() }

        case "paused":
            // Use the engine's frozen elapsed for a static display. Keep the timer
            // running (it now sends the frozen value) so the panel stays measured.
            let e = dict["elapsed"] as? Double ?? elapsedNow()
            pausedElapsed = e
            refreshCompact(elapsed: e)
            refreshExpanded(elapsed: e)
            if displayTimer == nil { startTimer() }

        case "finished":
            stopTimer()
            hasAutoPresented = false
            refreshCompact()
            refreshExpanded()

        default: // idle
            stopTimer()
            hasAutoPresented = false
            recordingStartedAt = 0
            refreshCompact()
            refreshExpanded()
        }
    }

    // MARK: - Command file writing

    private func writeCommand(_ command: String) {
        let dict: [String: Any] = ["command": command]
        guard let data = try? JSONSerialization.data(withJSONObject: dict) else { return }
        try? data.write(to: PluginPaths.commandFile)
    }

    // MARK: - RPC message handler

    private func handleMessage(_ msg: [String: Any]) {
        guard let method = msg["method"] as? String else { return }
        switch method {
        case RPCMethod.initialize:
            let id = msg["id"] ?? 1
            sendJSON(["jsonrpc": "2.0", "id": id, "result": ["name": "VideoLoom", "ready": true]])
            refreshCompact()

        case RPCMethod.action:
            if let params = msg["params"] as? [String: Any],
               let actionId = params["actionId"] as? String {
                writeCommand(actionId)
            }

        case RPCMethod.shutdown:
            stopTimer()
            exit(0)

        default:
            break
        }
    }

    // MARK: - stdin loop (background thread → dispatch to main)

    private func startStdinLoop() {
        Thread.detachNewThread {
            while true {
                guard let line = readLine(strippingNewline: true),
                      !line.isEmpty,
                      let data = line.data(using: .utf8),
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                else { continue }
                DispatchQueue.main.async { [weak self] in self?.handleMessage(json) }
            }
        }
    }
}
