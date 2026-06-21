import CoreGraphics
import ScreenCaptureKit

/// Turns a high-level `CaptureSource` into the concrete pieces an `SCStream`
/// needs: a content filter, the output pixel size (even, H.264-safe), and an
/// optional crop rectangle for region capture.
///
/// All four source kinds (display / window / application / region) are resolved
/// here so `ScreenCapturer` stays source-agnostic — it just consumes a
/// `Resolved` and configures the stream.
enum SourceResolver {

    struct Resolved {
        let filter: SCContentFilter
        let width: Int
        let height: Int
        /// Crop rect in the display's local points (top-left origin). Set only
        /// for `.region`; `nil` means capture the filter's full content.
        let sourceRect: CGRect?
    }

    enum ResolveError: Error, CustomStringConvertible {
        case displayNotFound(CGDirectDisplayID)
        case windowNotFound(CGWindowID)
        case applicationNotFound(String)
        case emptyRegion

        var description: String {
            switch self {
            case .displayNotFound(let id): return "Display \(id) not found among shareable content"
            case .windowNotFound(let id): return "Window \(id) not found (closed or off-screen?)"
            case .applicationNotFound(let bid): return "Application \(bid) has no shareable windows"
            case .emptyRegion: return "Capture region is empty"
            }
        }
    }

    /// Resolve `source` against the current shareable content.
    static func resolve(
        _ source: CaptureSource,
        resolution: ResolutionPolicy
    ) async throws -> Resolved {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false, onScreenWindowsOnly: false
        )

        switch source {
        case .display(let displayID):
            guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
                throw ResolveError.displayNotFound(displayID)
            }
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let (w, h) = displayPixelSize(display, resolution)
            return Resolved(filter: filter, width: w, height: h, sourceRect: nil)

        case .window(let windowID):
            guard let window = content.windows.first(where: { $0.windowID == windowID }) else {
                throw ResolveError.windowNotFound(windowID)
            }
            let filter = SCContentFilter(desktopIndependentWindow: window)
            let host = display(containing: window.frame, in: content.displays)
            let scale = host.map(backingScale(of:)) ?? 2
            let pixelW = Double(window.frame.width) * scale
            let pixelH = Double(window.frame.height) * scale
            let (w, h) = applyPolicy(width: pixelW, height: pixelH, resolution)
            return Resolved(filter: filter, width: w, height: h, sourceRect: nil)

        case .application(let bundleID):
            guard let app = content.applications.first(where: { $0.bundleIdentifier == bundleID }) else {
                throw ResolveError.applicationNotFound(bundleID)
            }
            // Host the capture on the display carrying the app's largest window,
            // falling back to the first display, then filter to just this app.
            let appWindows = content.windows.filter {
                $0.owningApplication?.bundleIdentifier == bundleID
            }
            let anchor = appWindows.max {
                $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height
            }
            let host = anchor.map { display(containing: $0.frame, in: content.displays) }
                ?? content.displays.first
            guard let display = host else {
                throw ResolveError.applicationNotFound(bundleID)
            }
            let filter = SCContentFilter(
                display: display, including: [app], exceptingWindows: []
            )
            let (w, h) = displayPixelSize(display, resolution)
            return Resolved(filter: filter, width: w, height: h, sourceRect: nil)

        case .region(let displayID, let rect):
            guard rect.width >= 1, rect.height >= 1 else { throw ResolveError.emptyRegion }
            guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
                throw ResolveError.displayNotFound(displayID)
            }
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let scale = backingScale(of: display)
            let pixelW = Double(rect.width) * scale
            let pixelH = Double(rect.height) * scale
            let (w, h) = applyPolicy(width: pixelW, height: pixelH, resolution)
            return Resolved(filter: filter, width: w, height: h, sourceRect: rect)
        }
    }

    // MARK: - Sizing helpers

    /// Native pixel size of a display, then the resolution policy applied.
    /// Falls back to the `SCDisplay` point frame scaled by 2 when the display
    /// mode can't be read (avoids `CGDisplayBounds`, which needs a window-server
    /// connection a CLI lacks).
    private static func displayPixelSize(
        _ display: SCDisplay,
        _ policy: ResolutionPolicy
    ) -> (Int, Int) {
        let nativeW: Double
        let nativeH: Double
        if let mode = CGDisplayCopyDisplayMode(display.displayID) {
            nativeW = Double(mode.pixelWidth)
            nativeH = Double(mode.pixelHeight)
        } else {
            nativeW = Double(display.frame.width) * 2
            nativeH = Double(display.frame.height) * 2
        }
        return applyPolicy(width: nativeW, height: nativeH, policy)
    }

    /// Apply the resolution policy and snap to even integers (H.264 requires
    /// even width/height).
    private static func applyPolicy(
        width: Double,
        height: Double,
        _ policy: ResolutionPolicy
    ) -> (Int, Int) {
        let (w, h): (Double, Double)
        switch policy {
        case .native:
            (w, h) = (width, height)
        case .scale(let factor):
            let clamped = min(max(factor, 0.1), 1.0)
            (w, h) = (width * clamped, height * clamped)
        case .fixed(let fw, let fh):
            (w, h) = (Double(fw), Double(fh))
        }
        let iw = Int(w.rounded())
        let ih = Int(h.rounded())
        return (max(2, iw - (iw % 2)), max(2, ih - (ih % 2)))
    }

    /// Backing scale (pixels per point) of a display; defaults to 2 (Retina) if
    /// the mode can't be read. Uses the `SCDisplay` point frame as the
    /// denominator so no window-server-only CG call is needed.
    private static func backingScale(of display: SCDisplay) -> Double {
        guard let mode = CGDisplayCopyDisplayMode(display.displayID) else { return 2 }
        let pointWidth = Double(display.frame.width)
        guard pointWidth > 0 else { return 2 }
        return Double(mode.pixelWidth) / pointWidth
    }

    /// The display whose point frame contains the centre of `rect`, falling back
    /// to the first display. Uses the already-fetched `SCDisplay` list rather
    /// than `CGGetDisplaysWithPoint` (which aborts without a window server).
    private static func display(containing rect: CGRect, in displays: [SCDisplay]) -> SCDisplay? {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        return displays.first(where: { $0.frame.contains(center) }) ?? displays.first
    }
}
