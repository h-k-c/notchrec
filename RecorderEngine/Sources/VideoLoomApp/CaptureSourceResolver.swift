import CoreGraphics
import RecorderEngine

enum SourceKind {
    case display
    case window
    case application
    case region
}

enum CaptureSourceResolver {
    static func resolve(source: SourceSelection) -> CaptureSource? {
        switch source.kind {
        case .display:
            if let id = source.displayID { return .display(displayID: id) }
            return .mainDisplay
        case .window:
            guard let id = source.windowID else { return nil }
            return .window(windowID: id)
        case .application:
            guard let bundleID = source.appBundleID else { return nil }
            return .application(bundleID: bundleID)
        case .region:
            guard let rect = source.region else { return nil }
            return .region(displayID: source.regionDisplayID ?? CGMainDisplayID(), rect: rect)
        }
    }
}
