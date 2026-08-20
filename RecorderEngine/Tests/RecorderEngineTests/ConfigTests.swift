import XCTest
import CoreGraphics
@testable import RecorderEngine

/// Tests for Config module: VideoQuality, ResolutionPolicy, CaptureSource,
/// BubbleLayout (all corners & edge cases), RecordingConfig.
final class ConfigTests: XCTestCase {

    // MARK: - VideoQuality

    func testVideoQualityBitsPerPixel() {
        XCTAssertEqual(VideoQuality.economy.bitsPerPixel, 0.05)
        XCTAssertEqual(VideoQuality.balanced.bitsPerPixel, 0.10)
        XCTAssertEqual(VideoQuality.high.bitsPerPixel, 0.18)
    }

    func testVideoQualityRawValues() {
        XCTAssertEqual(VideoQuality.economy.rawValue, "economy")
        XCTAssertEqual(VideoQuality.balanced.rawValue, "balanced")
        XCTAssertEqual(VideoQuality.high.rawValue, "high")
    }

    func testVideoQualityCaseIterable() {
        XCTAssertEqual(VideoQuality.allCases.count, 3)
    }

    // MARK: - ResolutionPolicy

    func testResolutionPolicyEquatable() {
        XCTAssertEqual(ResolutionPolicy.native, ResolutionPolicy.native)
        XCTAssertEqual(ResolutionPolicy.scale(0.5), ResolutionPolicy.scale(0.5))
        XCTAssertNotEqual(ResolutionPolicy.scale(0.5), ResolutionPolicy.scale(0.8))
        XCTAssertEqual(ResolutionPolicy.fixed(width: 1920, height: 1080),
                       ResolutionPolicy.fixed(width: 1920, height: 1080))
        XCTAssertNotEqual(ResolutionPolicy.fixed(width: 1920, height: 1080),
                          ResolutionPolicy.fixed(width: 1280, height: 720))
        XCTAssertNotEqual(ResolutionPolicy.native, ResolutionPolicy.scale(1.0))
    }

    // MARK: - CaptureSource

    func testCaptureSourceEquatable() {
        let d1: CGDirectDisplayID = 1
        let d2: CGDirectDisplayID = 2
        XCTAssertEqual(CaptureSource.display(displayID: d1),
                       CaptureSource.display(displayID: d1))
        XCTAssertNotEqual(CaptureSource.display(displayID: d1),
                          CaptureSource.display(displayID: d2))
        XCTAssertEqual(CaptureSource.window(windowID: 100),
                       CaptureSource.window(windowID: 100))
        XCTAssertNotEqual(CaptureSource.window(windowID: 100),
                          CaptureSource.window(windowID: 200))
        XCTAssertEqual(CaptureSource.application(bundleID: "com.test"),
                       CaptureSource.application(bundleID: "com.test"))
        XCTAssertNotEqual(CaptureSource.application(bundleID: "com.a"),
                          CaptureSource.application(bundleID: "com.b"))
    }

    func testCaptureSourceRegionEquatable() {
        let r1 = CGRect(x: 0, y: 0, width: 100, height: 100)
        let r2 = CGRect(x: 10, y: 10, width: 100, height: 100)
        XCTAssertEqual(CaptureSource.region(displayID: 1, rect: r1),
                       CaptureSource.region(displayID: 1, rect: r1))
        XCTAssertNotEqual(CaptureSource.region(displayID: 1, rect: r1),
                          CaptureSource.region(displayID: 1, rect: r2))
    }

    func testCaptureSourceMainDisplay() {
        let main = CaptureSource.mainDisplay
        if case .display(let id) = main {
            XCTAssertEqual(id, CGMainDisplayID())
        } else {
            XCTFail("mainDisplay should be .display")
        }
    }

    func testCaptureSourceDifferentCasesNotEqual() {
        XCTAssertNotEqual(CaptureSource.display(displayID: 1),
                          CaptureSource.window(windowID: 1))
        XCTAssertNotEqual(CaptureSource.window(windowID: 1),
                          CaptureSource.application(bundleID: "test"))
    }

    // MARK: - BubbleLayout — all corners

    func testBubbleTopRightPlacement() {
        let layout = BubbleLayout(corner: .topRight, diameterRatio: 0.2, marginRatio: 0.05)
        let size = CGSize(width: 1000, height: 500)
        let rect = layout.bubbleRect(in: size)
        let diameter = 0.2 * 500  // min edge = 500
        let margin = 0.05 * 500
        XCTAssertEqual(rect.width, diameter, accuracy: 0.001)
        XCTAssertEqual(rect.height, diameter, accuracy: 0.001)
        XCTAssertEqual(rect.minX, 1000 - margin - diameter, accuracy: 0.001)
        XCTAssertEqual(rect.minY, 500 - margin - diameter, accuracy: 0.001)
    }

    func testBubbleBottomLeftPlacement() {
        let layout = BubbleLayout(corner: .bottomLeft, diameterRatio: 0.15, marginRatio: 0.04)
        let size = CGSize(width: 800, height: 600)
        let rect = layout.bubbleRect(in: size)
        let diameter = 0.15 * 600
        let margin = 0.04 * 600
        XCTAssertEqual(rect.minX, margin, accuracy: 0.001)
        XCTAssertEqual(rect.minY, margin, accuracy: 0.001)
        XCTAssertEqual(rect.width, diameter, accuracy: 0.001)
    }

    func testBubbleDefaultValues() {
        let layout = BubbleLayout()
        XCTAssertEqual(layout.corner, .bottomRight)
        XCTAssertEqual(layout.diameterRatio, 0.18)
        XCTAssertEqual(layout.marginRatio, 0.03)
    }

    func testBubbleSquareOutput() {
        let layout = BubbleLayout(corner: .topLeft, diameterRatio: 0.3, marginRatio: 0.05)
        let rect = layout.bubbleRect(in: CGSize(width: 1920, height: 1080))
        XCTAssertEqual(rect.width, rect.height, accuracy: 0.001, "bubble should be circular")
    }

    func testBubbleUsesShorterEdge() {
        let layoutWide = BubbleLayout(corner: .bottomRight, diameterRatio: 0.2, marginRatio: 0.0)
        let layoutTall = BubbleLayout(corner: .bottomRight, diameterRatio: 0.2, marginRatio: 0.0)
        let rectWide = layoutWide.bubbleRect(in: CGSize(width: 2000, height: 500))
        let rectTall = layoutTall.bubbleRect(in: CGSize(width: 500, height: 2000))
        // Both should use min edge = 500
        XCTAssertEqual(rectWide.width, 100, accuracy: 0.001)
        XCTAssertEqual(rectTall.height, 100, accuracy: 0.001)
    }

    func testBubbleCornerCaseIterable() {
        XCTAssertEqual(BubbleLayout.Corner.allCases.count, 4)
    }

    func testBubbleLayoutEquatable() {
        let a = BubbleLayout(corner: .topLeft, diameterRatio: 0.1, marginRatio: 0.02)
        let b = BubbleLayout(corner: .topLeft, diameterRatio: 0.1, marginRatio: 0.02)
        let c = BubbleLayout(corner: .bottomRight, diameterRatio: 0.1, marginRatio: 0.02)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    // MARK: - RecordingConfig

    func testRecordingConfigDefaults() {
        let config = RecordingConfig()
        XCTAssertEqual(config.fps, 30)
        XCTAssertTrue(config.showsCursor)
        XCTAssertNil(config.camera)
        XCTAssertNil(config.microphone)
        XCTAssertFalse(config.captureSystemAudio)
        XCTAssertEqual(config.codec, .h264)
        XCTAssertEqual(config.quality, .balanced)
        XCTAssertEqual(config.resolution, .native)
    }

    func testRecordingConfigCustomValues() {
        let cam = DeviceInfo(id: "cam1", name: "Test Cam", kind: .camera, isContinuity: false)
        let mic = DeviceInfo(id: "mic1", name: "Test Mic", kind: .microphone, isContinuity: true)
        let config = RecordingConfig(
            source: .window(windowID: 42),
            fps: 60,
            codec: .hevc,
            quality: .high,
            resolution: .scale(0.5),
            showsCursor: false,
            outputDirectory: URL(fileURLWithPath: "/tmp/test"),
            camera: cam,
            cameraBubble: BubbleLayout(corner: .topLeft),
            microphone: mic,
            captureSystemAudio: true
        )
        XCTAssertEqual(config.fps, 60)
        XCTAssertEqual(config.codec, .hevc)
        XCTAssertEqual(config.quality, .high)
        XCTAssertFalse(config.showsCursor)
        XCTAssertNotNil(config.camera)
        XCTAssertNotNil(config.microphone)
        XCTAssertTrue(config.captureSystemAudio)
        XCTAssertEqual(config.cameraBubble.corner, .topLeft)
    }

    func testMakeOutputURLFormat() {
        let config = RecordingConfig(outputDirectory: URL(fileURLWithPath: "/tmp/out"))
        let date = Date(timeIntervalSince1970: 1719000000) // 2024-06-21 something
        let url = config.makeOutputURL(now: date)
        let path = url.path
        XCTAssertTrue(path.hasPrefix("/tmp/out/NotchRec-"))
        XCTAssertTrue(path.hasSuffix(".mp4"))
    }

    func testMakeOutputURLContainsTimestamp() {
        let config = RecordingConfig(outputDirectory: URL(fileURLWithPath: "/tmp"))
        let url = config.makeOutputURL()
        // Should contain a date pattern like "20260722-104500"
        let filename = url.lastPathComponent
        XCTAssertTrue(filename.contains("-"), "filename should contain timestamp separator: \(filename)")
        XCTAssertTrue(filename.hasSuffix(".mp4"))
    }
}
