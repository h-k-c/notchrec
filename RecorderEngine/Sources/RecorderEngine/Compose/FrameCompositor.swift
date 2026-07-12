import CoreImage
import CoreVideo
import CoreGraphics
import Metal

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

    // MARK: - State

    let outputSize: CGSize

    /// Metal-backed render context, reused across frames.
    private let context: CIContext
    /// BGRA pool sized to `outputSize`, reused across frames.
    private let pool: CVPixelBufferPool?
    /// Display P3 color space for rendering into the output buffer, matching
    /// the screen capture and the writer's color tag.
    private let colorSpace: CGColorSpace

    // MARK: - Init

    init(outputSize: CGSize) {
        self.outputSize = outputSize

        // Prefer Metal-backed rendering: it keeps composition off the CPU and
        // lets the GPU pipeline overlap with the encoder. Without this, Core
        // Image falls back to software rendering, which can't keep up at 60fps
        // on a 5K display.
        if let device = MTLCreateSystemDefaultDevice() {
            // `allowLowPower` is intentionally omitted — low-power GPUs on
            // MacBooks can drop frames when compositing at full display resolution.
            self.context = CIContext(mtlDevice: device)
        } else {
            self.context = CIContext()
        }

        // Render in Display P3 to match the P3 screen capture and the writer's P3
        // tag, so the composited (camera-bubble) path keeps wide-gamut colour too.
        self.colorSpace = CGColorSpace(name: CGColorSpace.displayP3)
            ?? CGColorSpace(name: CGColorSpace.sRGB)
            ?? CGColorSpaceCreateDeviceRGB()

        let width = Int(outputSize.width.rounded())
        let height = Int(outputSize.height.rounded())
        let bufferAttributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            // IOSurface backing lets the Metal renderer write directly into the
            // buffer without an extra GPU→CPU copy, keeping the frame on-GPU all
            // the way to the encoder.
            kCVPixelBufferIOSurfacePropertiesKey as String: [:],
        ]
        var createdPool: CVPixelBufferPool?
        CVPixelBufferPoolCreate(
            kCFAllocatorDefault,
            nil,
            bufferAttributes as CFDictionary,
            &createdPool
        )
        self.pool = createdPool
    }

    // MARK: - Compositing

    /// Composites a screen frame with an optional circular camera bubble.
    ///
    /// - Parameters:
    ///   - screen: The captured screen frame.
    ///   - camera: Optional camera pixel buffer for the bubble overlay.
    ///   - layout: Bubble positioning layout.
    ///   - cropRect: Optional crop rectangle in the screen's native coordinate
    ///     space (origin bottom-left). When set, the output is cropped to this
    ///     region before compositing. This is used for `.application` capture
    ///     mode to remove the surrounding black bars.
    func composite(
        screen: CVPixelBuffer,
        camera: CVPixelBuffer?,
        layout: BubbleLayout,
        cropRect: CGRect? = nil
    ) -> CVPixelBuffer? {
        // Cheap passthrough when there's no camera to overlay.
        guard let camera else {
            // Even without camera, apply crop if requested.
            if let cropRect {
                return cropToRect(screen, cropRect)
            }
            return screen
        }
        guard let pool else { return nil }

        let outputRect = CGRect(origin: .zero, size: outputSize)

        // Screen scaled/translated to exactly fill the output.
        var screenImage = CIImage(cvPixelBuffer: screen)
        let screenExtent = screenImage.extent
        guard screenExtent.width > 0, screenExtent.height > 0 else { return nil }

        // If a crop rect is provided, crop first (in screen's native coords,
        // origin bottom-left), then scale the cropped region to fill output.
        if let cropRect {
            let ciCrop = CGRect(
                x: cropRect.origin.x,
                y: cropRect.origin.y,
                width: cropRect.width,
                height: cropRect.height
            )
            screenImage = screenImage.cropped(to: ciCrop)
        }

        let filledScreen = screenImage
            .transformed(by: CGAffineTransform(scaleX: outputSize.width / screenImage.extent.width,
                                               y: outputSize.height / screenImage.extent.height))

        // Camera: center-crop to square, scale to bubble diameter, circle mask.
        let bubbleRect = layout.bubbleRect(in: outputSize)
        let bubble = makeBubble(from: camera, diameter: bubbleRect.width)
        let placedBubble = bubble.transformed(
            by: CGAffineTransform(translationX: bubbleRect.origin.x,
                                  y: bubbleRect.origin.y)
        )

        // Camera over screen, clamped to the output bounds.
        let composited = placedBubble
            .composited(over: filledScreen)
            .cropped(to: outputRect)

        // Render into a pooled buffer.
        var pixelBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer) == kCVReturnSuccess,
              let outBuffer = pixelBuffer else {
            return nil
        }

        context.render(
            composited,
            to: outBuffer,
            bounds: outputRect,
            colorSpace: colorSpace
        )
        return outBuffer
    }

    // MARK: - Bubble Constants

    /// Proportion of `diameter` used as the white ring stroke width.
    private static let ringWidthFactor:  CGFloat = 0.012
    /// Falloff half-width (px) for the circle-mask radial gradient — 1 px total for crisp AA.
    private static let maskFeather:      CGFloat = 0.5
    /// Alpha of the white ring at its outer edge.
    private static let ringAlpha:        CGFloat = 0.55

    // MARK: - Bubble Construction

    /// Builds a circular camera bubble of `diameter` pixels, positioned with its
    /// origin at (0,0) in Core Image space (origin bottom-left).
    private func makeBubble(from camera: CVPixelBuffer, diameter: CGFloat) -> CIImage {
        let cameraImage = CIImage(cvPixelBuffer: camera)
        let extent = cameraImage.extent

        // Center-crop to a square.
        let side = min(extent.width, extent.height)
        let cropOrigin = CGPoint(
            x: extent.origin.x + (extent.width - side) / 2,
            y: extent.origin.y + (extent.height - side) / 2
        )
        let squareRect = CGRect(origin: cropOrigin, size: CGSize(width: side, height: side))
        let square = cameraImage
            .cropped(to: squareRect)
            .transformed(by: CGAffineTransform(translationX: -cropOrigin.x, y: -cropOrigin.y))

        // Scale the square to the bubble diameter; origin now at (0,0).
        let scale = side > 0 ? diameter / side : 1
        let scaled = square.transformed(by: CGAffineTransform(scaleX: scale, y: scale))

        // Radial-gradient alpha mask: opaque inside the circle, clear outside.
        let radius = diameter / 2
        let center = CIVector(x: radius, y: radius)
        let mask = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": center,
            // Keep the falloff to a single pixel for a crisp, anti-aliased edge.
            "inputRadius0": radius - Self.maskFeather,
            "inputRadius1": radius + Self.maskFeather,
            "inputColor0": CIColor(red: 1, green: 1, blue: 1, alpha: 1),
            "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 0),
        ])?.outputImage?.cropped(to: CGRect(x: 0, y: 0, width: diameter, height: diameter))

        guard let mask else { return scaled }

        let masked = CIFilter(name: "CIBlendWithMask", parameters: [
            kCIInputImageKey: scaled,
            kCIInputMaskImageKey: mask,
        ])?.outputImage ?? scaled

        // Nice-to-have: subtle white ring drawn cheaply as a thin gradient band.
        let ringWidth: CGFloat = max(1, diameter * Self.ringWidthFactor)
        if let ring = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": center,
            "inputRadius0": radius - ringWidth,
            "inputRadius1": radius,
            "inputColor0": CIColor(red: 1, green: 1, blue: 1, alpha: 0),
            "inputColor1": CIColor(red: 1, green: 1, blue: 1, alpha: Self.ringAlpha),
        ])?.outputImage?.cropped(to: CGRect(x: 0, y: 0, width: diameter, height: diameter)),
           let ringMasked = CIFilter(name: "CIBlendWithMask", parameters: [
               kCIInputImageKey: ring,
               kCIInputMaskImageKey: mask,
           ])?.outputImage {
            return ringMasked.composited(over: masked)
        }

        return masked
    }

    // MARK: - Crop Helper

    /// Crops a pixel buffer to `cropRect` (bottom-left origin) and returns a new
    /// pooled buffer sized to the crop dimensions. Used for `.application`
    /// capture where the raw SCStream output is full-display but we only want
    /// the app's window bounding box.
    private func cropToRect(_ screen: CVPixelBuffer, _ cropRect: CGRect) -> CVPixelBuffer? {

        let image = CIImage(cvPixelBuffer: screen)
        let extent = image.extent
        guard extent.width > 0, extent.height > 0 else { return nil }

        // Clamp crop rect to the image bounds.
        let clamped = cropRect.intersection(extent)
        guard !clamped.isEmpty else { return nil }

        let cropped = image.cropped(to: clamped)

        let cw = Int(clamped.width.rounded())
        let ch = Int(clamped.height.rounded())
        guard cw > 0, ch > 0 else { return nil }

        // Create a temporary pool for the cropped size.
        let attrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: cw,
            kCVPixelBufferHeightKey as String: ch,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:],
        ]
        var tempPool: CVPixelBufferPool?
        CVPixelBufferPoolCreate(kCFAllocatorDefault, nil, attrs as CFDictionary, &tempPool)
        guard let p = tempPool else { return nil }

        var out: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, p, &out) == kCVReturnSuccess,
              let buffer = out else {
            return nil
        }

        context.render(cropped, to: buffer, bounds: CGRect(x: 0, y: 0, width: cw, height: ch), colorSpace: colorSpace)
        return buffer
    }
}
