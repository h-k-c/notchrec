import Foundation

struct PluginInstaller {
    static func install() {
        let pluginsDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Auralink/Plugins")
        try? FileManager.default.createDirectory(at: pluginsDir, withIntermediateDirectories: true)

        let bundleDir = pluginsDir.appendingPathComponent("com.videoloom.recorder.pingplugin")
        let contentsDir = bundleDir.appendingPathComponent("Contents")
        try? FileManager.default.createDirectory(at: contentsDir, withIntermediateDirectories: true)

        let manifest = """
        {
          "id": "com.videoloom.recorder",
          "name": "VideoLoom",
          "version": "1.0.0",
          "protocolVersion": "2.0",
          "author": "VideoLoom",
          "category": "tools",
          "executable": "VideoLoomPlugin",
          "slots": ["compact", "expanded"],
          "runMode": "always",
          "description": "录屏控制器",
          "icon": { "sfSymbol": "record.circle.fill", "color": "#FF3B30" }
        }
        """
        try? manifest.data(using: .utf8)?.write(
            to: contentsDir.appendingPathComponent("manifest.json"),
            options: .atomic
        )

        let execSrc = URL(fileURLWithPath: CommandLine.arguments[0])
            .deletingLastPathComponent()
            .appendingPathComponent("VideoLoomPlugin")
        guard FileManager.default.isExecutableFile(atPath: execSrc.path) else { return }

        let execDst = bundleDir.appendingPathComponent("VideoLoomPlugin")

        if isUpToDate(src: execSrc, dstDir: bundleDir) { return }

        try? FileManager.default.removeItem(at: execDst)
        try? FileManager.default.copyItem(at: execSrc, to: execDst)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: execDst.path)

        writeStamp(src: execSrc, dstDir: bundleDir)

        DispatchQueue.global(qos: .utility).async {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
            let identity = ProcessInfo.processInfo.environment["VIDEOLOOM_SIGN_IDENTITY"] ?? "-"
            proc.arguments = [
                "--force", "--options", "runtime",
                "--sign", identity,
                "--timestamp=none", execDst.path
            ]
            try? proc.run()
            proc.waitUntilExit()
        }
    }

    private static func isUpToDate(src: URL, dstDir: URL) -> Bool {
        let sidecar = dstDir.appendingPathComponent(".plugin-stamp")
        guard
            let attrs = try? FileManager.default.attributesOfItem(atPath: src.path),
            let mtime = attrs[.modificationDate] as? Date,
            let size  = attrs[.size] as? Int,
            let stamp = try? String(contentsOf: sidecar, encoding: .utf8)
        else { return false }
        return stamp == "\(size)-\(mtime.timeIntervalSince1970)"
    }

    private static func writeStamp(src: URL, dstDir: URL) {
        guard
            let attrs = try? FileManager.default.attributesOfItem(atPath: src.path),
            let mtime = attrs[.modificationDate] as? Date,
            let size  = attrs[.size] as? Int
        else { return }
        let stamp = "\(size)-\(mtime.timeIntervalSince1970)"
        try? stamp.write(to: dstDir.appendingPathComponent(".plugin-stamp"),
                         atomically: true, encoding: .utf8)
    }
}
