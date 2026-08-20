import XCTest
import CoreGraphics
@testable import RecorderEngine

/// Tests for Model module: RecorderState, RecorderEvent, RecorderEngineError.
final class ModelTests: XCTestCase {

    // MARK: - RecorderState

    func testStateIsActive() {
        XCTAssertFalse(RecorderState.idle.isActive)
        XCTAssertTrue(RecorderState.preparing.isActive)
        XCTAssertTrue(RecorderState.recording.isActive)
        XCTAssertTrue(RecorderState.stopping.isActive)
        XCTAssertFalse(RecorderState.error("fail").isActive)
    }

    func testStateEquatable() {
        XCTAssertEqual(RecorderState.idle, RecorderState.idle)
        XCTAssertEqual(RecorderState.preparing, RecorderState.preparing)
        XCTAssertEqual(RecorderState.recording, RecorderState.recording)
        XCTAssertEqual(RecorderState.stopping, RecorderState.stopping)
        XCTAssertEqual(RecorderState.error("a"), RecorderState.error("a"))
        XCTAssertNotEqual(RecorderState.error("a"), RecorderState.error("b"))
        XCTAssertNotEqual(RecorderState.idle, RecorderState.recording)
    }

    // MARK: - RecorderEvent

    func testEventCanBeConstructed() {
        let stateChanged = RecorderEvent.stateChanged(.recording)
        let duration = RecorderEvent.durationUpdated(1.5)
        let finished = RecorderEvent.finished(URL(fileURLWithPath: "/tmp/test.mp4"))
        let failed = RecorderEvent.failed("some error")
        let lowDisk = RecorderEvent.lowDiskSpace(bytesFree: 100_000_000)

        // Verify they can be pattern-matched
        if case .stateChanged(let s) = stateChanged {
            XCTAssertEqual(s, .recording)
        } else { XCTFail() }

        if case .durationUpdated(let d) = duration {
            XCTAssertEqual(d, 1.5, accuracy: 0.001)
        } else { XCTFail() }

        if case .finished(let url) = finished {
            XCTAssertEqual(url.lastPathComponent, "test.mp4")
        } else { XCTFail() }

        if case .failed(let msg) = failed {
            XCTAssertEqual(msg, "some error")
        } else { XCTFail() }

        if case .lowDiskSpace(let bytes) = lowDisk {
            XCTAssertEqual(bytes, 100_000_000)
        } else { XCTFail() }
    }

    // MARK: - RecorderEngineError

    func testErrorDescriptions() {
        XCTAssertEqual(RecorderEngineError.alreadyRecording.errorDescription, "Already recording")
        XCTAssertEqual(RecorderEngineError.notRecording.errorDescription, "Not currently recording")
        XCTAssertEqual(RecorderEngineError.permissionDenied.errorDescription, "Screen recording permission required")
    }

    func testSourceUnavailableDescription() {
        let err = RecorderEngineError.sourceUnavailable("Display 99")
        XCTAssertEqual(err.errorDescription, "Capture source unavailable: Display 99")
    }

    func testWriterFailedDescription() {
        let nsErr = NSError(domain: "test", code: 42, userInfo: [NSLocalizedDescriptionKey: "disk full"])
        let err = RecorderEngineError.writerFailed(nsErr)
        XCTAssertTrue(err.errorDescription?.contains("disk full") == true)
    }

    func testCaptureFailedDescription() {
        let nsErr = NSError(domain: "test", code: 7, userInfo: [NSLocalizedDescriptionKey: "timeout"])
        let err = RecorderEngineError.captureFailed(nsErr)
        XCTAssertTrue(err.errorDescription?.contains("timeout") == true)
    }

    func testErrorLocalizedError() {
        // Verify RecorderEngineError conforms to LocalizedError
        let err: Error = RecorderEngineError.alreadyRecording
        XCTAssertTrue(err.localizedDescription.contains("Already recording"))
    }
}
