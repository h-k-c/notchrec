import XCTest
import CoreMedia
@testable import RecorderEngine

/// Extended tests for MovieWriter (static helpers) and DiskSpaceMonitor.
final class WriterTests: XCTestCase {

    // MARK: - MovieWriter.recommendedBitrate — quality variants

    func testBitrateEconomyLowerThanBalanced() {
        let economy = MovieWriter.recommendedBitrate(width: 1920, height: 1080, fps: 30, codec: .h264, quality: .economy)
        let balanced = MovieWriter.recommendedBitrate(width: 1920, height: 1080, fps: 30, codec: .h264, quality: .balanced)
        XCTAssertLessThan(economy, balanced)
    }

    func testBitrateHighHigherThanBalanced() {
        let balanced = MovieWriter.recommendedBitrate(width: 1920, height: 1080, fps: 30, codec: .h264, quality: .balanced)
        let high = MovieWriter.recommendedBitrate(width: 1920, height: 1080, fps: 30, codec: .h264, quality: .high)
        XCTAssertGreaterThan(high, balanced)
    }

    func testBitrateHEVCEconomy() {
        // Use large enough dimensions so the result doesn't hit the floor clamp.
        let h264 = MovieWriter.recommendedBitrate(width: 3840, height: 2160, fps: 30, codec: .h264, quality: .economy)
        let hevc = MovieWriter.recommendedBitrate(width: 3840, height: 2160, fps: 30, codec: .hevc, quality: .economy)
        XCTAssertLessThan(hevc, h264)
    }

    func testBitrateHEVCHigh() {
        let h264 = MovieWriter.recommendedBitrate(width: 3840, height: 2160, fps: 60, codec: .h264, quality: .high)
        let hevc = MovieWriter.recommendedBitrate(width: 3840, height: 2160, fps: 60, codec: .hevc, quality: .high)
        XCTAssertLessThan(hevc, h264)
    }

    func testBitrateWithOddFPS() {
        // fps=0 should be treated as 1 (max(fps, 1))
        let zero = MovieWriter.recommendedBitrate(width: 1920, height: 1080, fps: 0, codec: .h264)
        let one = MovieWriter.recommendedBitrate(width: 1920, height: 1080, fps: 1, codec: .h264)
        XCTAssertEqual(zero, one, "fps=0 should be clamped to fps=1")
    }

    func testBitrateNegativeFPS() {
        let neg = MovieWriter.recommendedBitrate(width: 1920, height: 1080, fps: -10, codec: .h264)
        let one = MovieWriter.recommendedBitrate(width: 1920, height: 1080, fps: 1, codec: .h264)
        XCTAssertEqual(neg, one, "negative fps should be clamped to 1")
    }

    func testBitrateSmallDimensionsHitFloor() {
        let tiny = MovieWriter.recommendedBitrate(width: 10, height: 10, fps: 1, codec: .hevc, quality: .economy)
        XCTAssertGreaterThanOrEqual(tiny, 2_000_000, "should clamp to minimum bitrate")
    }

    func testBitrateLargeDimensionsHitCeiling() {
        let huge = MovieWriter.recommendedBitrate(width: 15360, height: 8640, fps: 120, codec: .h264, quality: .high)
        XCTAssertLessThanOrEqual(huge, 80_000_000, "should clamp to maximum bitrate")
    }

    func testBitrateCommonResolutions() {
        // 720p30 balanced H.264
        let hd720 = MovieWriter.recommendedBitrate(width: 1280, height: 720, fps: 30, codec: .h264, quality: .balanced)
        XCTAssertTrue(hd720 >= 2_000_000 && hd720 <= 80_000_000)

        // 1080p60 balanced H.264
        let hd1080 = MovieWriter.recommendedBitrate(width: 1920, height: 1080, fps: 60, codec: .h264, quality: .balanced)
        XCTAssertTrue(hd1080 > hd720, "1080p60 should have higher bitrate than 720p30")

        // 4K60 high HEVC
        let uhd4k = MovieWriter.recommendedBitrate(width: 3840, height: 2160, fps: 60, codec: .hevc, quality: .high)
        XCTAssertTrue(uhd4k > hd1080, "4K60 high should be higher than 1080p60 balanced")
    }

    // MARK: - MovieWriter.WriterError

    func testWriterErrorDescriptions() {
        XCTAssertEqual(MovieWriter.WriterError.cannotCreateWriter.description, "Failed to create AVAssetWriter")
        XCTAssertEqual(MovieWriter.WriterError.cannotAddVideoInput.description, "Failed to add video input")
    }

    func testWriterErrorNotWritingDescription() {
        let err = MovieWriter.WriterError.notWriting(.failed)
        XCTAssertTrue(err.description.contains("not in writing state"))
    }

    // MARK: - DiskSpaceMonitor (additional)

    func testDiskThresholdValues() {
        XCTAssertEqual(DiskSpaceMonitor.warningThreshold, 2_000_000_000)
        XCTAssertEqual(DiskSpaceMonitor.criticalThreshold, 500_000_000)
    }

    func testAvailableBytesForTempDirectory() {
        let bytes = DiskSpaceMonitor.availableBytes(at: FileManager.default.temporaryDirectory)
        XCTAssertNotNil(bytes)
        XCTAssertGreaterThan(bytes ?? 0, 0)
    }

    func testAvailableBytesForFileURL() {
        // URL pointing to a file (not directory) — should resolve to parent dir
        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("test.mp4")
        let bytes = DiskSpaceMonitor.availableBytes(at: fileURL)
        XCTAssertNotNil(bytes)
        XCTAssertGreaterThan(bytes ?? 0, 0)
    }
}
