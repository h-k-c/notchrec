import CoreImage
import CoreVideo
import CoreGraphics

/// Composites a screen frame with an optional circular camera bubble using
/// Core Image (Metal-backed `CIContext`). Pure transform: same inputs →
/// same output. No capture, no writing, no UI.
///
/// Contract (do not change without updating the engine):
/// - `init(outputSize:)` sets the fixed output pixel size and creates a
///   `CVPixelBufferPool` (BGRA) + a Metal `CIContext` for rendering.
/// - `composite(screen:camera:layout:)`:
///     - If `camera == nil`, returns `screen` unchanged (cheap passthrough).
///     - Otherwise renders `screen` scaled to fill `outputSize`, then overlays
///       `camera` cropped to a centered square, masked to a circle, placed at
///       `layout.bubbleRect(in: outputSize)`. Coordinates are Core Image's
///       (origin bottom-left) — `BubbleLayout.bubbleRect` already uses that.
///     - Returns a pooled `CVPixelBuffer` (outputSize, BGRA) or `nil` on failure.
/// - Must be safe to call repeatedly from a single serial queue (the engine's
///   composition queue). Reuse the pool/context across calls.
final class FrameCompositor: @unchecked Sendable {

    let outputSize: CGSize

    init(outputSize: CGSize) {
        self.outputSize = outputSize
        // TODO(agent): create CVPixelBufferPool(BGRA, outputSize) and a
        // Metal-backed CIContext (CIContext(mtlDevice:) when available, else
        // CIContext(options:)). Store both for reuse.
    }

    /// Composite one screen frame with an optional circular camera bubble.
    func composite(
        screen: CVPixelBuffer,
        camera: CVPixelBuffer?,
        layout: BubbleLayout
    ) -> CVPixelBuffer? {
        // TODO(agent): implement per the contract above.
        // Passthrough placeholder so the package compiles until implemented:
        return camera == nil ? screen : screen
    }
}
