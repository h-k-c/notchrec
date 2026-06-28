import CoreGraphics
import RecorderEngine

enum SourceKind {
    case display
    case window
    case application
    case region
}

enum CaptureSourceResolver {
    static func resolve(
        kind: SourceKind,
        displayID: CGDirectDisplayID?,
        windowID: CGWindowID?,
        appBundleID: String?,
        region: CGRect?,
        regionDisplayID: CGDirectDisplayID?
    ) -> CaptureSource? {
        switch kind {
        case .display:
            if let id = displayID { return .display(displayID: id) }
            return .mainDisplay
        case .window:
            guard let id = windowID else { return nil }
            return .window(windowID: id)
        case .application:
            guard let bundleID = appBundleID else { return nil }
            return .application(bundleID: bundleID)
        case .region:
            guard let rect = region else { return nil }
            return .region(displayID: regionDisplayID ?? CGMainDisplayID(), rect: rect)
        }
    }
}
