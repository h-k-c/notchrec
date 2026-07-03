import Foundation

struct PluginInstaller {
    static func install() {
        DispatchQueue.global(qos: .utility).async { performInstall() }
    }

    private static func performInstall() {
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

        // Stage → sign → atomic rename: the island can launch the executable as
        // soon as FSEvents fires, so it must never observe an unsigned or
        // half-copied binary (macOS kills processes whose binary is rewritten).
        let execTmp = bundleDir.appendingPathComponent(".VideoLoomPlugin.staging")
        try? FileManager.default.removeItem(at: execTmp)
        do {
            try FileManager.default.copyItem(at: execSrc, to: execTmp)
        } catch { return }
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: execTmp.path)

        // The packaged plugin binary already carries the developer-account
        // signature; re-signing here would downgrade it to ad-hoc (no env var
        // when launched from Finder). Only sign copies that fail verification,
        // e.g. raw `swift build` output during development.
        if runCodesign(["--verify", execTmp.path]) != 0 {
            let identity = ProcessInfo.processInfo.environment["VIDEOLOOM_SIGN_IDENTITY"] ?? "-"
            let status = runCodesign([
                "--force", "--options", "runtime",
                "--sign", identity,
                "--timestamp=none", execTmp.path
            ])
            guard status == 0 else {
                try? FileManager.default.removeItem(at: execTmp)
                return
            }
        }

        guard rename(execTmp.path, execDst.path) == 0 else {
            try? FileManager.default.removeItem(at: execTmp)
            return
        }
        writeStamp(src: execSrc, dstDir: bundleDir)
    }

    /// Runs /usr/bin/codesign with the given arguments; returns the exit
    /// status, or -1 if the process couldn't be launched.
    private static func runCodesign(_ arguments: [String]) -> Int32 {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        proc.arguments = arguments
        do {
            try proc.run()
            proc.waitUntilExit()
        } catch { return -1 }
        return proc.terminationStatus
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
