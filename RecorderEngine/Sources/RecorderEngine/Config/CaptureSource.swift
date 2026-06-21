import CoreGraphics

/// What to capture. P1 only implements `.display`; window/application/region
/// arrive in P4. Kept as an enum so the public API is stable from the start.
public enum CaptureSource: Sendable, Equatable {
    /// An entire display, identified by its `CGDirectDisplayID`.
    case display(displayID: CGDirectDisplayID)
    // case window(windowID: CGWindowID)        // P4
    // case application(bundleID: String)        // P4
    // case region(displayID: CGDirectDisplayID, rect: CGRect)  // P4

    /// Convenience: the main display.
    public static var mainDisplay: CaptureSource {
        .display(displayID: CGMainDisplayID())
    }
}
