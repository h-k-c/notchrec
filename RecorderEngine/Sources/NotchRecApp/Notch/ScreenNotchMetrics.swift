import AppKit
import CoreGraphics

// MARK: - NSScreen + built-in detection

extension NSScreen {
    /// Whether this screen is the built-in display (e.g. MacBook internal screen).
    var isBuiltin: Bool {
        guard let screenNumber = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return false
        }
        return CGDisplayIsBuiltin(screenNumber.uint32Value) != 0
    }
}

// MARK: - ScreenNotchMetrics

/// Centralizes system notch detection and fallbacks.
/// Directly ported from PingIsland.
struct ScreenNotchMetrics: Equatable {
    static let fallbackClosedHeight: CGFloat = 32
    static let fallbackNotchWidth: CGFloat = 180
    static let fallbackSize = CGSize(width: 224, height: 38)

    let size: CGSize
    let hasPhysicalNotch: Bool

    var closedHeight: CGFloat {
        hasPhysicalNotch ? size.height : Self.fallbackClosedHeight
    }

    static func detect(
        screenFrame: CGRect,
        safeAreaTop: CGFloat,
        auxiliaryTopLeftWidth: CGFloat?,
        auxiliaryTopRightWidth: CGFloat?
    ) -> ScreenNotchMetrics {
        let detectedHeight = ceil(safeAreaTop)
        guard detectedHeight > 0 else {
            return ScreenNotchMetrics(
                size: Self.fallbackSize,
                hasPhysicalNotch: false
            )
        }

        let leftPadding = max(0, auxiliaryTopLeftWidth ?? 0)
        let rightPadding = max(0, auxiliaryTopRightWidth ?? 0)
        let detectedWidth: CGFloat

        if leftPadding > 0, rightPadding > 0 {
            // Exact physical notch width: screen minus left/right safe areas.
            detectedWidth = ceil(screenFrame.width - leftPadding - rightPadding)
        } else {
            detectedWidth = Self.fallbackNotchWidth
        }

        return ScreenNotchMetrics(
            size: CGSize(width: detectedWidth, height: detectedHeight),
            hasPhysicalNotch: true
        )
    }
}
