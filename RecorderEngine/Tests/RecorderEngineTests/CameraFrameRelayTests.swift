import XCTest
import CoreVideo
@testable import RecorderEngine

/// Tests for CameraFrameRelay: thread-safe latest-frame handoff.
final class CameraFrameRelayTests: XCTestCase {

    private func makeBuffer(width: Int = 64, height: Int = 64) -> CVPixelBuffer {
        var pb: CVPixelBuffer?
        let attrs: [String: Any] = [
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        CVPixelBufferCreate(kCFAllocatorDefault, width, height,
                            kCVPixelFormatType_32BGRA, attrs as CFDictionary, &pb)
        return pb!
    }

    func testCurrentReturnsNilInitially() {
        let relay = CameraFrameRelay()
        XCTAssertNil(relay.current())
    }

    func testUpdateAndCurrent() {
        let relay = CameraFrameRelay()
        let buf = makeBuffer()
        relay.update(buf)
        XCTAssertNotNil(relay.current())
        XCTAssertTrue(relay.current() === buf)
    }

    func testUpdateReplacesPreviousFrame() {
        let relay = CameraFrameRelay()
        let first = makeBuffer()
        let second = makeBuffer()
        relay.update(first)
        relay.update(second)
        XCTAssertTrue(relay.current() === second)
    }

    func testClearRemovesFrame() {
        let relay = CameraFrameRelay()
        relay.update(makeBuffer())
        XCTAssertNotNil(relay.current())
        relay.clear()
        XCTAssertNil(relay.current())
    }

    func testClearOnEmptyRelayIsNoOp() {
        let relay = CameraFrameRelay()
        relay.clear()
        XCTAssertNil(relay.current())
    }

    func testConcurrentAccess() {
        let relay = CameraFrameRelay()
        let iterations = 1000
        let group = DispatchGroup()
        let writeQueue = DispatchQueue(label: "test.writer")
        let readQueue = DispatchQueue(label: "test.reader")

        group.enter()
        writeQueue.async {
            for _ in 0..<iterations {
                relay.update(self.makeBuffer())
            }
            group.leave()
        }

        group.enter()
        readQueue.async {
            for _ in 0..<iterations {
                _ = relay.current()
            }
            group.leave()
        }

        let result = group.wait(timeout: .now() + 5)
        XCTAssertEqual(result, .success, "concurrent access should complete without timeout")
        // No crash = thread safety verified
    }
}
