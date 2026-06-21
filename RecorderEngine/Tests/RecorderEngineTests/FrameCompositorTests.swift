import XCTest
import CoreVideo
import CoreImage
@testable import RecorderEngine

/// Deterministic validation of the circular camera-bubble composite, without
/// needing camera hardware or permissions: feed solid-colour synthetic frames
/// and assert the camera colour lands inside the bubble and the screen colour
/// everywhere else.
final class FrameCompositorTests: XCTestCase {

    // BGRA solid-colour helpers ------------------------------------------------

    /// Make a `width`×`height` BGRA pixel buffer filled with one colour.
    private func makeBuffer(width: Int, height: Int, r: UInt8, g: UInt8, b: UInt8) -> CVPixelBuffer {
        var pb: CVPixelBuffer?
        let attrs: [String: Any] = [
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault, width, height,
            kCVPixelFormatType_32BGRA, attrs as CFDictionary, &pb
        )
        XCTAssertEqual(status, kCVReturnSuccess)
        let buffer = pb!
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        for y in 0..<height {
            let row = base + y * rowBytes
            for x in 0..<width {
                let px = row + x * 4
                px[0] = b; px[1] = g; px[2] = r; px[3] = 255  // BGRA
            }
        }
        return buffer
    }

    /// Read a pixel as (r, g, b). `y` is a top-down row index (image space).
    private func pixel(_ buffer: CVPixelBuffer, x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8) {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        let px = base + y * rowBytes + x * 4
        return (px[2], px[1], px[0])
    }

    // Tests --------------------------------------------------------------------

    func testCameraBubbleLandsInBubbleRegionAndScreenElsewhere() throws {
        let w = 640, h = 480
        let screen = makeBuffer(width: w, height: h, r: 0, g: 0, b: 255)   // blue screen
        let camera = makeBuffer(width: 320, height: 320, r: 255, g: 0, b: 0) // red camera

        let layout = BubbleLayout(corner: .bottomRight, diameterRatio: 0.25, marginRatio: 0.04)
        let compositor = FrameCompositor(outputSize: CGSize(width: w, height: h))

        let out = try XCTUnwrap(
            compositor.composite(screen: screen, camera: camera, layout: layout),
            "compositor returned nil"
        )
        XCTAssertEqual(CVPixelBufferGetWidth(out), w)
        XCTAssertEqual(CVPixelBufferGetHeight(out), h)

        // Bubble centre, in Core Image (origin bottom-left) coords → convert to
        // a top-down row index for reading.
        let bubble = layout.bubbleRect(in: CGSize(width: w, height: h))
        let cx = Int(bubble.midX)
        let cyTopDown = h - 1 - Int(bubble.midY)
        let inBubble = pixel(out, x: cx, y: cyTopDown)

        // Top-left screen corner — far from a bottom-right bubble.
        let corner = pixel(out, x: 20, y: 20)

        // Inside the bubble the camera (red) should dominate.
        XCTAssertGreaterThan(inBubble.r, 180, "bubble centre should be red (camera)")
        XCTAssertLessThan(inBubble.b, 80, "bubble centre should not be blue")

        // Outside the bubble the screen (blue) should dominate.
        XCTAssertGreaterThan(corner.b, 180, "corner should be blue (screen)")
        XCTAssertLessThan(corner.r, 80, "corner should not be red")
    }

    func testNoCameraReturnsScreenUnchanged() {
        let w = 320, h = 240
        let screen = makeBuffer(width: w, height: h, r: 0, g: 0, b: 255)
        let compositor = FrameCompositor(outputSize: CGSize(width: w, height: h))

        let out = compositor.composite(screen: screen, camera: nil, layout: BubbleLayout())
        // Passthrough: identical buffer reference.
        XCTAssertNotNil(out)
        XCTAssertTrue(out === screen, "no-camera path should pass the screen buffer through")
    }
}
