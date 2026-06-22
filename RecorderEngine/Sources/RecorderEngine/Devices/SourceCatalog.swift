import AppKit
import CoreGraphics
import Foundation
import ScreenCaptureKit

/// Enumerates capturable windows and applications via ScreenCaptureKit. Maps
/// `SCWindow` / `SCRunningApplication` to the pure `WindowInfo` / `AppInfo`
/// value types — no ScreenCaptureKit types leak out.
///
/// Mirrors `DeviceCatalog` (cameras/mics) for on-screen capture sources.
///
/// Contract (do not change without updating the engine):
/// - `windows()` returns on-screen capturable windows, most-relevant first.
/// - `applications()` returns apps owning >=1 such window, sorted by name.
enum SourceCatalog {

    /// On-screen capturable windows, most-relevant first. Excludes our own
    /// windows, off-screen/zero-size windows, and tiny system chrome.
    static func windows() async throws -> [WindowInfo] {
        try await keptWindows()
            .sorted { area($0.frame) > area($1.frame) }
            .map(makeWindowInfo)
    }

    /// Capturable displays, main display first.
    static func displays() async throws -> [DisplayInfo] {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false, onScreenWindowsOnly: false
        )
        let mainID = CGMainDisplayID()

        // Real, user-facing names ("Built-in Retina Display", "LG UltraFine"…)
        // come from NSScreen, matched to the SCDisplay by CG display ID.
        let namesByID: [CGDirectDisplayID: String] = Dictionary(
            uniqueKeysWithValues: NSScreen.screens.compactMap { screen in
                guard let number = screen.deviceDescription[
                    NSDeviceDescriptionKey("NSScreenNumber")
                ] as? CGDirectDisplayID else { return nil }
                return (number, screen.localizedName)
            }
        )

        var fallbackIndex = 1
        let infos: [DisplayInfo] = content.displays.map { display in
            let isMain = display.displayID == mainID
            let name: String
            if let real = namesByID[display.displayID], !real.isEmpty {
                name = real
            } else if isMain {
                name = "Main Display"
            } else {
                fallbackIndex += 1
                name = "Display \(fallbackIndex)"
            }
            return DisplayInfo(
                id: display.displayID,
                name: name,
                width: display.width,
                height: display.height,
                isMain: isMain
            )
        }
        return infos.sorted { lhs, rhs in lhs.isMain && !rhs.isMain }
    }

    /// Applications that currently own at least one on-screen window,
    /// sorted by name. `windowCount` = number of such windows.
    static func applications() async throws -> [AppInfo] {
        let windows = try await keptWindows()

        // Group the same filtered windows by owning bundle id.
        var apps: [String: (name: String, count: Int)] = [:]
        for window in windows {
            guard let app = window.owningApplication else { continue }
            let bundleID = app.bundleIdentifier
            guard !bundleID.isEmpty else { continue }
            apps[bundleID, default: (app.applicationName, 0)].count += 1
        }

        return apps
            .map { AppInfo(id: $0.key, name: $0.value.name, windowCount: $0.value.count) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    // MARK: - Shared filtering

    /// Bundle identifiers for menubar/dock/system chrome we never offer as sources.
    private static let excludedBundleIDs: Set<String> = [
        "com.apple.dock",
        "com.apple.controlcenter",
        "com.apple.WindowManager",
    ]

    /// The on-screen windows we keep, before ordering. Used by both entry points
    /// so window and application listings stay consistent.
    private static func keptWindows() async throws -> [SCWindow] {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false,
            onScreenWindowsOnly: true
        )
        return content.windows.filter(isKept)
    }

    /// Drop off-screen windows, tiny system chrome, our own windows, and known
    /// menubar/dock/system-chrome apps. Empty titles are kept — many real
    /// windows expose none.
    private static func isKept(_ window: SCWindow) -> Bool {
        guard window.isOnScreen else { return false }
        guard window.frame.width >= 40, window.frame.height >= 40 else { return false }

        if let bundleID = window.owningApplication?.bundleIdentifier {
            if bundleID == Bundle.main.bundleIdentifier { return false }
            if excludedBundleIDs.contains(bundleID) { return false }
        }
        return true
    }

    // MARK: - Mapping

    private static func makeWindowInfo(_ window: SCWindow) -> WindowInfo {
        WindowInfo(
            id: window.windowID,
            title: window.title ?? "",
            appName: window.owningApplication?.applicationName ?? "",
            bundleID: window.owningApplication?.bundleIdentifier,
            frame: window.frame
        )
    }

    private static func area(_ frame: CGRect) -> CGFloat {
        frame.width * frame.height
    }
}
