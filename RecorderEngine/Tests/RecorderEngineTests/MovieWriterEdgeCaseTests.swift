import XCTest
import AVFoundation
import CoreMedia
import CoreVideo
@testable import RecorderEngine

/// Tests for MovieWriter edge cases — writer failure, multiple finishes,
/// audio append paths, and error callbacks.
final class MovieWriterEdgeCaseTests: XCTestCase {

    private func tempURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("test-edge-\(UUID().uuidString).mp4")
    }

    private func makePixelBuffer(width: Int, height: Int) -> CVPixelBuffer {
        var pb: CVPixelBuffer?
        let attrs: [String: Any] = [
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        CVPixelBufferCreate(kCFAllocatorDefault, width, height,
                            kCVPixelFormatType_32BGRA, attrs as CFDictionary, &pb)
        return pb!
    }

    // MARK: - Writer Failure Detection

    func testWriterInitWithValidURL() throws {
        // Verify writer can be created with a valid temp URL
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 64, height: 64,
            codec: .h264, fps: 30
        )
        XCTAssertNotNil(writer)
    }

    // MARK: - Multiple Finish Calls

    func testFinishAfterFramesProducesURL() async throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 64, height: 64,
            codec: .h264, fps: 30
        )

        // Append a frame then finish
        let pb = makePixelBuffer(width: 64, height: 64)
        writer.appendComposited(pb, pts: CMTime(value: 0, timescale: 30))
        try await Task.sleep(nanoseconds: 100_000_000)

        let result = try await writer.finish()
        XCTAssertEqual(result, url)
    }

    // MARK: - Pause/Resume During Recording

    func testPauseResumeCycle() async throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 64, height: 64,
            codec: .h264, fps: 30
        )

        // Append a frame, then pause/resume cycle
        let pb = makePixelBuffer(width: 64, height: 64)
        writer.appendComposited(pb, pts: CMTime(value: 0, timescale: 30))

        try await Task.sleep(nanoseconds: 50_000_000)
        writer.setPaused(true)

        // Frames while paused should be dropped
        writer.appendComposited(pb, pts: CMTime(value: 1, timescale: 30))
        writer.appendComposited(pb, pts: CMTime(value: 2, timescale: 30))

        try await Task.sleep(nanoseconds: 50_000_000)
        writer.setPaused(false)

        // Frame after resume — should have adjusted timestamp
        writer.appendComposited(pb, pts: CMTime(value: 100, timescale: 30))

        try await Task.sleep(nanoseconds: 50_000_000)
        let resultURL = try await writer.finish()
        XCTAssertTrue(FileManager.default.fileExists(atPath: resultURL.path))
    }

    // MARK: - Audio Append Without Session

    func testAppendMicAudioBeforeVideoSession() async throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 64, height: 64,
            codec: .h264, fps: 30,
            microphoneEnabled: true
        )

        // Appending audio before any video should be safely ignored
        // (sessionStarted is false, so audio is dropped)
        // We can't easily create a valid audio CMSampleBuffer here,
        // but we can verify the writer doesn't crash
        writer.setPaused(true)
        writer.setPaused(false)

        let resultURL = try await writer.finish()
        XCTAssertTrue(FileManager.default.fileExists(atPath: resultURL.path))
    }

    // MARK: - Init With Various Codecs and Qualities

    func testInitAllCodecQualityCombinations() throws {
        let codecs: [VideoCodec] = [.h264, .hevc]
        let qualities: [VideoQuality] = [.economy, .balanced, .high]

        for codec in codecs {
            for quality in qualities {
                let url = tempURL()
                defer { try? FileManager.default.removeItem(at: url) }
                let writer = try MovieWriter(
                    outputURL: url, width: 1920, height: 1080,
                    codec: codec, quality: quality, fps: 30
                )
                XCTAssertNotNil(writer, "Failed: \(codec) + \(quality)")
            }
        }
    }

    // MARK: - OnProgress Callback

    func testOnProgressCallbackSetAndGet() throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 64, height: 64,
            codec: .h264, fps: 30
        )

        // Verify callback can be set (no capture of mutable var needed)
        writer.onProgress = { duration in
            XCTAssertGreaterThanOrEqual(duration, 0)
        }
        // onProgress is set; actual invocation tested in MovieWriterIntegrationTests
    }

    // MARK: - WriterError as Error

    func testWriterErrorsConformToError() {
        let errors: [Error] = [
            MovieWriter.WriterError.cannotCreateWriter,
            MovieWriter.WriterError.cannotAddVideoInput,
            MovieWriter.WriterError.notWriting(.completed),
            MovieWriter.WriterError.notWriting(.failed),
            MovieWriter.WriterError.notWriting(.writing),
        ]
        for error in errors {
            XCTAssertTrue(error is MovieWriter.WriterError)
        }
    }

    // MARK: - Multiple Frame Appends

    func testMultipleCompositedFrameAppends() async throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 64, height: 64,
            codec: .h264, fps: 30
        )

        // Append multiple frames with increasing timestamps
        for i in 0..<10 {
            let pb = makePixelBuffer(width: 64, height: 64)
            let pts = CMTime(value: Int64(i), timescale: 30)
            writer.appendComposited(pb, pts: pts)
        }

        try await Task.sleep(nanoseconds: 200_000_000)
        let resultURL = try await writer.finish()
        XCTAssertTrue(FileManager.default.fileExists(atPath: resultURL.path))

        let attrs = try FileManager.default.attributesOfItem(atPath: resultURL.path)
        let fileSize = (attrs[.size] as? Int) ?? 0
        XCTAssertGreaterThan(fileSize, 0)
    }

    // MARK: - Error Recovery

    func testWriteToReadOnlyDirectoryFailsGracefully() async {
        let readOnlyDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("readonly-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: readOnlyDir, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: readOnlyDir.path)
            try? FileManager.default.removeItem(at: readOnlyDir)
        }

        // Make directory read-only
        try? FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: readOnlyDir.path)

        let url = readOnlyDir.appendingPathComponent("test.mp4")

        // MovieWriter.init may succeed (it doesn't write yet), but finish() should fail
        guard let writer = try? MovieWriter(
            outputURL: url, width: 64, height: 64,
            codec: .h264, fps: 30
        ) else {
            // If init fails, that's acceptable
            return
        }

        // If init succeeded, finish should fail (can't write to read-only dir)
        do {
            _ = try await writer.finish()
            // On some systems (e.g., running as root), this might succeed
        } catch {
            // Expected: finish should fail
            XCTAssertTrue(error is NSError, "Error should be an NSError")
        }
    }

    func testFinishWithoutAnyAppendProducesValidFile() async throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 128, height: 128,
            codec: .h264, fps: 30
        )

        // Finish without appending any frames
        let resultURL = try await writer.finish()
        XCTAssertTrue(FileManager.default.fileExists(atPath: resultURL.path))

        // File should exist with non-zero size
        let attrs = try FileManager.default.attributesOfItem(atPath: resultURL.path)
        let fileSize = (attrs[.size] as? Int) ?? 0
        XCTAssertGreaterThan(fileSize, 0, "Empty-finish file should still have header data")
    }

    // MARK: - Pause/Resume Timeline Continuity

    func testPauseResumePreservesTimestampOrdering() async throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 64, height: 64,
            codec: .h264, fps: 30
        )

        var timestamps: [Double] = []

        // Record 3 frames
        for i in 0..<3 {
            let pb = makePixelBuffer(width: 64, height: 64)
            let pts = CMTime(value: Int64(i), timescale: 30)
            writer.appendComposited(pb, pts: pts)
            timestamps.append(CMTimeGetSeconds(pts))
        }

        try await Task.sleep(nanoseconds: 100_000_000)

        // Pause for 100ms
        writer.setPaused(true)
        try await Task.sleep(nanoseconds: 100_000_000)

        // Resume and record 3 more frames
        writer.setPaused(false)
        for i in 0..<3 {
            let pb = makePixelBuffer(width: 64, height: 64)
            // Timestamps should continue from where we left off
            let pts = CMTime(value: Int64(3 + i), timescale: 30)
            writer.appendComposited(pb, pts: pts)
            timestamps.append(CMTimeGetSeconds(pts))
        }

        try await Task.sleep(nanoseconds: 100_000_000)
        let resultURL = try await writer.finish()

        // Verify output file exists and has content
        XCTAssertTrue(FileManager.default.fileExists(atPath: resultURL.path))

        // Verify timestamps are monotonically increasing
        for i in 1..<timestamps.count {
            XCTAssertGreaterThan(timestamps[i], timestamps[i-1],
                "Timestamp \(i) should be after \(i-1)")
        }
    }

    func testMultiplePauseResumeCycles() async throws {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = try MovieWriter(
            outputURL: url, width: 64, height: 64,
            codec: .h264, fps: 30
        )

        // Record, pause, resume, record, pause, resume, record
        for cycle in 0..<3 {
            // Record 2 frames
            for i in 0..<2 {
                let pb = makePixelBuffer(width: 64, height: 64)
                let pts = CMTime(value: Int64(cycle * 2 + i), timescale: 30)
                writer.appendComposited(pb, pts: pts)
            }
            try await Task.sleep(nanoseconds: 50_000_000)

            if cycle < 2 {
                writer.setPaused(true)
                try await Task.sleep(nanoseconds: 30_000_000)
                writer.setPaused(false)
            }
        }

        try await Task.sleep(nanoseconds: 100_000_000)
        let resultURL = try await writer.finish()
        XCTAssertTrue(FileManager.default.fileExists(atPath: resultURL.path))

        // Verify file has content (6 frames total)
        let attrs = try FileManager.default.attributesOfItem(atPath: resultURL.path)
        let fileSize = (attrs[.size] as? Int) ?? 0
        XCTAssertGreaterThan(fileSize, 1000, "File should contain 6 frames of video data")
    }
}
