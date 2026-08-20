import XCTest
import CoreVideo
import CoreImage
import CoreGraphics
@testable import RecorderEngine

/// Extended tests for FrameCompositor — crop rect, edge cases, and pool behavior.
final class FrameCompositorExtendedTests: XCTestCase {

    // MARK: - Helpers

    private func makeBuffer(width: Int, height: Int, r: UInt8 = 0, g: UInt8 = 0, b: UInt8 = 0) -> CVPixelBuffer {
        var pb: CVPixelBuffer?
        let attrs: [String: Any] = [
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        CVPixelBufferCreate(kCFAllocatorDefault, width, height,
                            kCVPixelFormatType_32BGRA, attrs as CFDictionary, &pb)
        let buffer = pb!
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        for y in 0..<height {
            let row = base + y * rowBytes
            for x in 0..<width {
                let px = row + x * 4
                px[0] = b; px[1] = g; px[2] = r; px[3] = 255
            }
        }
        return buffer
    }

    private func pixel(_ buffer: CVPixelBuffer, x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8) {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        let px = base + y * rowBytes + x * 4
        return (px[2], px[1], px[0])
    }

    // MARK: - Output Size

    func testOutputSizePreserved() {
        let compositor = FrameCompositor(outputSize: CGSize(width: 1280, height: 720))
        XCTAssertEqual(compositor.outputSize.width, 1280)
        XCTAssertEqual(compositor.outputSize.height, 720)
    }

    // MARK: - Passthrough

    func testNoCameraNoCropReturnsSameBuffer() {
        let screen = makeBuffer(width: 100, height: 100)
        let compositor = FrameCompositor(outputSize: CGSize(width: 100, height: 100))
        let out = compositor.composite(screen: screen, camera: nil, layout: BubbleLayout())
        XCTAssertTrue(out === screen, "should return the same buffer reference")
    }

    // MARK: - All Corners With Camera

    func testCompositorWithTopLeftBubble() {
        let w = 320, h = 240
        let screen = makeBuffer(width: w, height: h, r: 0, g: 0, b: 255)
        let camera = makeBuffer(width: 160, height: 160, r: 255, g: 0, b: 0)

        let layout = BubbleLayout(corner: .topLeft, diameterRatio: 0.2, marginRatio: 0.02)
        let compositor = FrameCompositor(outputSize: CGSize(width: w, height: h))

        let out = compositor.composite(screen: screen, camera: camera, layout: layout)
        XCTAssertNotNil(out)
        if let out = out {
            XCTAssertEqual(CVPixelBufferGetWidth(out), w)
            XCTAssertEqual(CVPixelBufferGetHeight(out), h)
            
            // Bubble centre in top-down coords
            let bubble = layout.bubbleRect(in: CGSize(width: w, height: h))
            let cx = Int(bubble.midX)
            let cyTopDown = h - 1 - Int(bubble.midY)
            let inBubble = pixel(out, x: cx, y: cyTopDown)
            
            // Far corner should be screen (blue)
            let corner = pixel(out, x: w - 20, y: 20)
            
            XCTAssertGreaterThan(inBubble.r, 180, "bubble centre should be red (camera)")
            XCTAssertLessThan(inBubble.b, 80, "bubble centre should not be blue")
            XCTAssertGreaterThan(corner.b, 180, "corner should be blue (screen)")
            XCTAssertLessThan(corner.r, 80, "corner should not be red")
        }
    }

    func testCompositorWithTopRightBubble() {
        let w = 320, h = 240
        let screen = makeBuffer(width: w, height: h, r: 0, g: 0, b: 255)
        let camera = makeBuffer(width: 160, height: 160, r: 255, g: 0, b: 0)

        let layout = BubbleLayout(corner: .topRight, diameterRatio: 0.2, marginRatio: 0.02)
        let compositor = FrameCompositor(outputSize: CGSize(width: w, height: h))

        let out = compositor.composite(screen: screen, camera: camera, layout: layout)
        XCTAssertNotNil(out)
        if let out = out {
            XCTAssertEqual(CVPixelBufferGetWidth(out), w)
            XCTAssertEqual(CVPixelBufferGetHeight(out), h)
            
            let bubble = layout.bubbleRect(in: CGSize(width: w, height: h))
            let cx = Int(bubble.midX)
            let cyTopDown = h - 1 - Int(bubble.midY)
            let inBubble = pixel(out, x: cx, y: cyTopDown)
            
            let corner = pixel(out, x: 20, y: 20)
            
            XCTAssertGreaterThan(inBubble.r, 180, "bubble centre should be red (camera)")
            XCTAssertGreaterThan(corner.b, 180, "corner should be blue (screen)")
        }
    }

    func testCompositorWithBottomLeftBubble() {
        let w = 320, h = 240
        let screen = makeBuffer(width: w, height: h, r: 0, g: 0, b: 255)
        let camera = makeBuffer(width: 160, height: 160, r: 255, g: 0, b: 0)

        let layout = BubbleLayout(corner: .bottomLeft, diameterRatio: 0.2, marginRatio: 0.02)
        let compositor = FrameCompositor(outputSize: CGSize(width: w, height: h))

        let out = compositor.composite(screen: screen, camera: camera, layout: layout)
        XCTAssertNotNil(out)
        if let out = out {
            XCTAssertEqual(CVPixelBufferGetWidth(out), w)
            XCTAssertEqual(CVPixelBufferGetHeight(out), h)
            
            let bubble = layout.bubbleRect(in: CGSize(width: w, height: h))
            let cx = Int(bubble.midX)
            let cyTopDown = h - 1 - Int(bubble.midY)
            let inBubble = pixel(out, x: cx, y: cyTopDown)
            
            let corner = pixel(out, x: w - 20, y: h - 20)
            
            XCTAssertGreaterThan(inBubble.r, 180, "bubble centre should be red (camera)")
            XCTAssertGreaterThan(corner.b, 180, "corner should be blue (screen)")
        }
    }

    // MARK: - Repeated Compositing

    func testRepeatedCompositingDoesNotCrash() {
        let w = 160, h = 120
        let screen = makeBuffer(width: w, height: h, r: 0, g: 0, b: 255)
        let camera = makeBuffer(width: 80, height: 80, r: 255, g: 0, b: 0)
        let layout = BubbleLayout()
        let compositor = FrameCompositor(outputSize: CGSize(width: w, height: h))

        var lastOutput: CVPixelBuffer?
        for i in 0..<50 {
            let out = compositor.composite(screen: screen, camera: camera, layout: layout)
            XCTAssertNotNil(out, "Iteration \(i) should produce output")
            if let out = out {
                XCTAssertEqual(CVPixelBufferGetWidth(out), w)
                XCTAssertEqual(CVPixelBufferGetHeight(out), h)
                lastOutput = out
            }
        }
        // Final output should still be valid
        XCTAssertNotNil(lastOutput)
    }
}
