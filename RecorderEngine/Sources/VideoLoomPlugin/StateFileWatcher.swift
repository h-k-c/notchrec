// VideoLoom Plugin — kqueue-based file watcher for island-state.json
import Foundation

func watchStateFile(onChange: @escaping () -> Void) {
    let appSupport = PluginPaths.appSupport
    let stateFile = PluginPaths.stateFile

    try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
    if !FileManager.default.fileExists(atPath: stateFile.path) {
        FileManager.default.createFile(atPath: stateFile.path, contents: nil)
    }
    let fd = open(stateFile.path, O_EVTONLY)
    guard fd >= 0 else { pluginLog("watchStateFile: open failed"); return }
    pluginLog("watchStateFile: fd=\(fd) path=\(stateFile.path)")

    let source = DispatchSource.makeFileSystemObjectSource(
        fileDescriptor: fd,
        eventMask: [.write, .extend, .rename, .delete],
        queue: .main
    )
    source.setEventHandler {
        let data = source.data
        pluginLog("kqueue event fired, flags=\(data)")
        onChange()
        // If the file was deleted/renamed (atomic write), re-watch the new inode.
        if data.contains(.delete) || data.contains(.rename) {
            source.cancel()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                watchStateFile(onChange: onChange)
            }
        }
    }
    source.setCancelHandler { close(fd) }
    source.resume()

    onChange()
}
