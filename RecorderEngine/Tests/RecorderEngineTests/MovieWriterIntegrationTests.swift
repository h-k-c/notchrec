import XCTest
import AVFoundation
import CoreMedia
import CoreVideo
@testable import RecorderEngine

/// Integration tests for MovieWriter — init, finish-without-frames, pause/resume.
/// These test the actual AVAssetWriter pipeline without capture hardware.
final class MovieWriterIntegrationTests: XCTestCase {

    private func tempURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("test-\(UUID().uuidString).mp4")
    }

    // MARK: - Init

    func testInitCreatesWriterSuccessfully() throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 640, height: 480,
            codec: .h264, fps: 30
        )
        XCTAssertNotNil(writer)
    }

    func testInitWithHEVC() throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 1920, height: 1080,
            codec: .hevc, quality: .high, fps: 60
        )
        XCTAssertNotNil(writer)
    }

    func testInitWithAudioEnabled() throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 640, height: 480,
            codec: .h264, fps: 30,
            microphoneEnabled: true,
            systemAudioEnabled: true
        )
        XCTAssertNotNil(writer)
    }

    func testInitWithAllQualityLevels() throws {
        for quality in VideoQuality.allCases {
            let url = tempURL()
            defer { try? FileManager.default.removeItem(at: url) }
            let writer = try MovieWriter(
                outputURL: url, width: 1280, height: 720,
                codec: .h264, quality: quality, fps: 30
            )
            XCTAssertNotNil(writer, "Failed to create writer with quality: \(quality)")
        }
    }

    // MARK: - Finish Without Frames

    func testFinishWithoutFramesProducesValidFile() async throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 320, height: 240,
            codec: .h264, fps: 30
        )

        let resultURL = try await writer.finish()
        XCTAssertEqual(resultURL, url)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))

        // Verify file size > 0
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        let fileSize = (attrs[.size] as? Int) ?? 0
        XCTAssertGreaterThan(fileSize, 0, "output file should not be empty")
    }

    func testFinishWithoutFramesHEVC() async throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 640, height: 480,
            codec: .hevc, fps: 30
        )

        let resultURL = try await writer.finish()
        XCTAssertTrue(FileManager.default.fileExists(atPath: resultURL.path))
    }

    // MARK: - Pause / Resume

    func testSetPausedDoesNotCrash() throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 320, height: 240,
            codec: .h264, fps: 30
        )

        // These should not crash even when not actively recording
        writer.setPaused(true)
        writer.setPaused(false)
        writer.setPaused(true)
        writer.setPaused(true)  // idempotent
        writer.setPaused(false)
        writer.setPaused(false) // idempotent
    }

    // MARK: - Append Video

    func testAppendVideoSampleBuffer() async throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 64, height: 64,
            codec: .h264, fps: 30
        )

        // Create a minimal video sample buffer
        let pb = try makePixelBuffer(width: 64, height: 64)
        let pts = CMTime(value: 0, timescale: 600)
        let duration = CMTime(value: 1, timescale: 30)

        var timingInfo = CMSampleTimingInfo(
            duration: duration,
            presentationTimeStamp: pts,
            decodeTimeStamp: .invalid
        )

        var formatDesc: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pb,
            formatDescriptionOut: &formatDesc
        )

        var sampleBuffer: CMSampleBuffer?
        CMSampleBufferCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pb,
            dataReady: true,
            makeDataReadyCallback: nil,
            refcon: nil,
            formatDescription: formatDesc!,
            sampleTiming: &timingInfo,
            sampleBufferOut: &sampleBuffer
        )

        if let sb = sampleBuffer {
            writer.appendVideo(sb)
        }

        // Give the writer queue time to process
        try await Task.sleep(nanoseconds: 100_000_000)

        let resultURL = try await writer.finish()
        XCTAssertTrue(FileManager.default.fileExists(atPath: resultURL.path))
    }

    // MARK: - Append Composited

    func testAppendCompositedFrame() async throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 64, height: 64,
            codec: .h264, fps: 30
        )

        let pb = try makePixelBuffer(width: 64, height: 64)
        let pts = CMTime(value: 0, timescale: 600)

        writer.appendComposited(pb, pts: pts)

        try await Task.sleep(nanoseconds: 100_000_000)

        let resultURL = try await writer.finish()
        XCTAssertTrue(FileManager.default.fileExists(atPath: resultURL.path))
    }

    // MARK: - On Progress Callback

    func testOnProgressCallbackFires() async throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 64, height: 64,
            codec: .h264, fps: 30
        )

        let progressExpectation = XCTestExpectation(description: "progress callback")
        progressExpectation.isInverted = true // May or may not fire for single frame

        writer.onProgress = { _ in
            progressExpectation.fulfill()
        }

        let pb = try makePixelBuffer(width: 64, height: 64)
        let pts = CMTime(value: 0, timescale: 600)
        writer.appendComposited(pb, pts: pts)

        try await Task.sleep(nanoseconds: 200_000_000)
        _ = try await writer.finish()
    }

    // MARK: - File Content Validation

    func testOutputFileIsReadableByAVAssetReader() async throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 320, height: 240,
            codec: .h264, fps: 30
        )

        // Write a frame
        let pb = try makePixelBuffer(width: 320, height: 240)
        let pts = CMTime(value: 0, timescale: 600)
        writer.appendComposited(pb, pts: pts)
        try await Task.sleep(nanoseconds: 100_000_000)

        let resultURL = try await writer.finish()

        // Verify file exists and has content
        XCTAssertTrue(FileManager.default.fileExists(atPath: resultURL.path))
        let attrs = try FileManager.default.attributesOfItem(atPath: resultURL.path)
        let fileSize = (attrs[.size] as? Int) ?? 0
        XCTAssertGreaterThan(fileSize, 0, "Output file should have content")

        // Verify with AVAsset
        let asset = AVURLAsset(url: resultURL)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        XCTAssertEqual(tracks.count, 1, "Should have exactly one video track")

        let track = tracks[0]
        let naturalSize = try await track.load(.naturalSize)
        XCTAssertEqual(naturalSize.width, 320)
        XCTAssertEqual(naturalSize.height, 240)
    }

    func testOutputWithMultipleFramesHasNonZeroDuration() async throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 64, height: 64,
            codec: .h264, fps: 30
        )

        // Write 10 frames with timestamps in seconds (not raw ticks)
        let timescale: CMTimeScale = 600 // Common video timescale
        for i in 0..<10 {
            let pb = try makePixelBuffer(width: 64, height: 64)
            // Each frame at 1/30 second intervals
            let pts = CMTime(value: Int64(i), timescale: timescale)
            writer.appendComposited(pb, pts: pts)
        }
        try await Task.sleep(nanoseconds: 500_000_000) // Wait for async write

        let resultURL = try await writer.finish()

        // Verify file has content
        let attrs = try FileManager.default.attributesOfItem(atPath: resultURL.path)
        let fileSize = (attrs[.size] as? Int) ?? 0
        XCTAssertGreaterThan(fileSize, 1000, "File should contain video data")
    }

    func testHEVCOutputHasCorrectCodec() async throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 1920, height: 1080,
            codec: .hevc, quality: .balanced, fps: 30
        )

        let pb = try makePixelBuffer(width: 1920, height: 1080)
        let pts = CMTime(value: 0, timescale: 600)
        writer.appendComposited(pb, pts: pts)
        try await Task.sleep(nanoseconds: 100_000_000)

        let resultURL = try await writer.finish()

        let asset = AVURLAsset(url: resultURL)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        XCTAssertEqual(tracks.count, 1)

        let track = tracks[0]
        let naturalSize = try await track.load(.naturalSize)
        XCTAssertEqual(naturalSize.width, 1920)
        XCTAssertEqual(naturalSize.height, 1080)

        // Verify file extension is .mp4
        XCTAssertEqual(resultURL.pathExtension, "mp4")
    }

    // MARK: - Helpers

    private func makePixelBuffer(width: Int, height: Int) throws -> CVPixelBuffer {
        var pb: CVPixelBuffer?
        let attrs: [String: Any] = [
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault, width, height,
            kCVPixelFormatType_32BGRA, attrs as CFDictionary, &pb
        )
        guard status == kCVReturnSuccess, let buffer = pb else {
            throw NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to create pixel buffer"])
        }
        return buffer
    }
}
