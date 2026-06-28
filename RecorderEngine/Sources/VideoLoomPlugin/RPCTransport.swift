// VideoLoom Plugin — JSON-RPC transport (stdout write + stderr log)
import Foundation

private let outputQueue = DispatchQueue(label: "com.videoloom.plugin.output")

func pluginLog(_ msg: String) {
    var s = "[VideoLoomPlugin] \(msg)\n"
    s.withUTF8 { ptr in
        _ = write(2, ptr.baseAddress!, ptr.count)
    }
}

func sendJSON(_ dict: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: dict) else { return }
    let method = dict["method"] as? String ?? "response"
    pluginLog("send: \(method)")
    outputQueue.async {
        var line = data
        line.append(UInt8(ascii: "\n"))
        FileHandle.standardOutput.write(line)
    }
}
