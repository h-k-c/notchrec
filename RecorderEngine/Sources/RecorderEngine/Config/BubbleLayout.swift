import CoreGraphics

/// Placement of the circular camera bubble within the output frame.
/// Ratios are relative to the **shorter** output edge so the bubble keeps a
/// consistent visual size regardless of aspect ratio.
public struct BubbleLayout: Sendable, Equatable {
    public enum Corner: String, Sendable, Equatable, CaseIterable {
        case topLeft
        case topRight
        case bottomLeft
        case bottomRight
    }

    public var corner: Corner
    /// Bubble diameter as a fraction of `min(width, height)` — e.g. `0.18`.
    public var diameterRatio: Double
    /// Gap from the frame edges as a fraction of `min(width, height)` — e.g. `0.03`.
    public var marginRatio: Double

    public init(
        corner: Corner = .bottomRight,
        diameterRatio: Double = 0.18,
        marginRatio: Double = 0.03
    ) {
        self.corner = corner
        self.diameterRatio = diameterRatio
        self.marginRatio = marginRatio
    }

    /// Resolves the bubble's circular frame (origin + size, in pixels) for a
    /// given output size. Shared helper so the compositor and any preview UI
    /// agree on geometry.
    public func bubbleRect(in outputSize: CGSize) -> CGRect {
        let minEdge = Swift.min(outputSize.width, outputSize.height)
        let diameter = minEdge * diameterRatio
        let margin = minEdge * marginRatio
        let x: CGFloat
        let y: CGFloat
        switch corner {
        case .topLeft:
            x = margin
            y = outputSize.height - margin - diameter
        case .topRight:
            x = outputSize.width - margin - diameter
            y = outputSize.height - margin - diameter
        case .bottomLeft:
            x = margin
            y = margin
        case .bottomRight:
            x = outputSize.width - margin - diameter
            y = margin
        }
        return CGRect(x: x, y: y, width: diameter, height: diameter)
    }
}
