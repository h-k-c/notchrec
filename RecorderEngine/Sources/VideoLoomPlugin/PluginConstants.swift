// VideoLoom Plugin — shared constants
import Foundation

enum PluginPaths {
    static let appSupport = FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask
    )[0].appendingPathComponent("com.videoloom")

    static let stateFile = appSupport.appendingPathComponent("island-state.json")
    static let commandFile = appSupport.appendingPathComponent("island-command.json")
}

enum RPCMethod {
    static let initialize = "initialize"
    static let action = "action"
    static let shutdown = "shutdown"
    static let islandCompact = "island/compact"
    static let islandExpanded = "island/expanded"
    static let islandAutoPresent = "island/autoPresent"
}
