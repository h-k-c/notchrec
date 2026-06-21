import CoreGraphics

/// What to capture. Kept as an enum so the public API is stable across phases.
///
/// - `.display`     full screen (P1)
/// - `.window`      a single window, following it across spaces (P4)
/// - `.application` every window of one app on its display (P4)
/// - `.region`      a sub-rectangle of a display (P4)
public enum CaptureSource: Sendable, Equatable {
    /// An entire display, identified by its `CGDirectDisplayID`.
    case display(displayID: CGDirectDisplayID)
    /// A single window, identified by its `CGWindowID`.
    case window(windowID: CGWindowID)
    /// All on-screen windows belonging to the app with this bundle identifier.
    case application(bundleID: String)
    /// A sub-rectangle of a display, in that display's point coordinates
    /// (top-left origin, matching `CGDisplayBounds`).
    case region(displayID: CGDirectDisplayID, rect: CGRect)

    /// Convenience: the main display.
    public static var mainDisplay: CaptureSource {
        .display(displayID: CGMainDisplayID())
    }
}
