import XCTest
import CoreGraphics
@testable import RecorderEngine

/// Pure-logic regression tests — no capture devices, no permissions needed.
final class LogicTests: XCTestCase {

    // MARK: - Bitrate heuristic

    func testBitrateScalesWithPixelsAndFrameRate() {
        let low = MovieWriter.recommendedBitrate(width: 1280, height: 720, fps: 30, codec: .h264)
        let high = MovieWriter.recommendedBitrate(width: 1280, height: 720, fps: 60, codec: .h264)
        XCTAssertGreaterThan(high, low, "double the frame rate should raise the bitrate")
    }

    func testHEVCCheaperThanH264() {
        let h264 = MovieWriter.recommendedBitrate(width: 1920, height: 1080, fps: 30, codec: .h264)
        let hevc = MovieWriter.recommendedBitrate(width: 1920, height: 1080, fps: 30, codec: .hevc)
        XCTAssertLessThan(hevc, h264, "HEVC target should be lower at equal dimensions")
    }

    func testBitrateClampedToCeiling() {
        // An 8K-ish surface would compute far above the cap; must clamp to 80 Mbps.
        let huge = MovieWriter.recommendedBitrate(width: 7680, height: 4320, fps: 60, codec: .h264)
        XCTAssertLessThanOrEqual(huge, 80_000_000)
    }

    func testBitrateClampedToFloor() {
        let tiny = MovieWriter.recommendedBitrate(width: 64, height: 64, fps: 10, codec: .hevc)
        XCTAssertGreaterThanOrEqual(tiny, 2_000_000)
    }

    // MARK: - Disk thresholds

    func testDiskThresholdOrdering() {
        XCTAssertGreaterThan(DiskSpaceMonitor.warningThreshold, DiskSpaceMonitor.criticalThreshold)
    }

    func testAvailableBytesForRootVolume() {
        let bytes = DiskSpaceMonitor.availableBytes(at: URL(fileURLWithPath: "/"))
        XCTAssertNotNil(bytes)
        XCTAssertGreaterThan(bytes ?? 0, 0)
    }

    // MARK: - Bubble layout geometry

    func testBubbleBottomRightPlacement() {
        let layout = BubbleLayout(corner: .bottomRight, diameterRatio: 0.2, marginRatio: 0.05)
        let size = CGSize(width: 1000, height: 500)            // min edge 500
        let rect = layout.bubbleRect(in: size)
        XCTAssertEqual(rect.width, 100, accuracy: 0.001)        // 0.2 * 500
        XCTAssertEqual(rect.height, 100, accuracy: 0.001)
        XCTAssertEqual(rect.minX, 1000 - 25 - 100, accuracy: 0.001)  // width - margin - d
        XCTAssertEqual(rect.minY, 25, accuracy: 0.001)          // margin (bottom origin)
    }

    func testBubbleTopLeftPlacement() {
        let layout = BubbleLayout(corner: .topLeft, diameterRatio: 0.1, marginRatio: 0.02)
        let size = CGSize(width: 800, height: 600)              // min edge 600
        let rect = layout.bubbleRect(in: size)
        XCTAssertEqual(rect.width, 60, accuracy: 0.001)
        XCTAssertEqual(rect.minX, 12, accuracy: 0.001)          // margin
        XCTAssertEqual(rect.minY, 600 - 12 - 60, accuracy: 0.001)
    }
}
