import CoreGraphics

/// A capturable display. Build a `CaptureSource.display(displayID:)` from `id`.
public struct DisplayInfo: Sendable, Identifiable, Equatable {
    public let id: CGDirectDisplayID
    /// Friendly label, e.g. "Main Display" or "Display 2".
    public let name: String
    /// Point dimensions of the display.
    public let width: Int
    public let height: Int
    public let isMain: Bool

    public init(id: CGDirectDisplayID, name: String, width: Int, height: Int, isMain: Bool) {
        self.id = id
        self.name = name
        self.width = width
        self.height = height
        self.isMain = isMain
    }
}

/// A capturable on-screen window, surfaced for source pickers (settings window,
/// the PingIsland card). Build a `CaptureSource.window(windowID:)` from `id`.
public struct WindowInfo: Sendable, Identifiable, Equatable {
    public let id: CGWindowID
    /// The window's title, or "" when the app exposes none.
    public let title: String
    /// Display name of the owning application (e.g. "Safari").
    public let appName: String
    /// Bundle identifier of the owning application, when known.
    public let bundleID: String?
    /// Window frame in display points (top-left origin).
    public let frame: CGRect

    public init(
        id: CGWindowID,
        title: String,
        appName: String,
        bundleID: String?,
        frame: CGRect
    ) {
        self.id = id
        self.title = title
        self.appName = appName
        self.bundleID = bundleID
        self.frame = frame
    }
}

/// A capturable application (all of its on-screen windows). Build a
/// `CaptureSource.application(bundleID:)` from `id`.
public struct AppInfo: Sendable, Identifiable, Equatable {
    /// Bundle identifier, used as the stable id.
    public let id: String
    /// Display name (e.g. "Safari").
    public let name: String
    /// Number of on-screen windows currently owned by the app.
    public let windowCount: Int

    public init(id: String, name: String, windowCount: Int) {
        self.id = id
        self.name = name
        self.windowCount = windowCount
    }
}
