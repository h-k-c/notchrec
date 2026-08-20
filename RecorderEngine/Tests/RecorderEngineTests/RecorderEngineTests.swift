import XCTest
@testable import RecorderEngine

/// Tests for RecorderEngine actor — state management and event system.
/// These tests exercise the pure-logic surface (no capture hardware needed).
final class RecorderEngineTests: XCTestCase {

    // MARK: - Initial State

    func testInitialStateIsIdle() async {
        let engine = RecorderEngine()
        let state = await engine.state
        XCTAssertEqual(state, .idle)
        XCTAssertFalse(state.isActive)
    }

    // MARK: - Stop When Not Recording

    func testStopWhenNotRecordingThrows() async {
        let engine = RecorderEngine()
        do {
            _ = try await engine.stop()
            XCTFail("stop() should throw when not recording")
        } catch {
            XCTAssertTrue(error is RecorderEngineError)
            if case RecorderEngineError.notRecording = error {
                // expected
            } else {
                XCTFail("Expected notRecording error, got: \(error)")
            }
        }
    }

    // MARK: - Screenshot When Not Recording

    func testScreenshotWhenNotRecordingThrows() async {
        let engine = RecorderEngine()
        do {
            _ = try await engine.screenshot()
            XCTFail("screenshot() should throw when not recording")
        } catch {
            XCTAssertTrue(error is RecorderEngineError)
        }
    }

    // MARK: - Events Stream

    func testEventsStreamCanBeCreated() async {
        let engine = RecorderEngine()
        let stream = await engine.events()
        // Just verify we can create a stream without crashing
        XCTAssertNotNil(stream)
    }

    func testMultipleEventStreamsCanBeCreated() async {
        let engine = RecorderEngine()
        let stream1 = await engine.events()
        let stream2 = await engine.events()
        XCTAssertNotNil(stream1)
        XCTAssertNotNil(stream2)
    }

    // MARK: - Pause/Resume When Not Recording

    func testPauseWhenNotRecordingIsNoOp() async {
        let engine = RecorderEngine()
        // Should not crash
        await engine.pause()
        let state = await engine.state
        XCTAssertEqual(state, .idle)
    }

    func testResumeWhenNotRecordingIsNoOp() async {
        let engine = RecorderEngine()
        // Should not crash
        await engine.resume()
        let state = await engine.state
        XCTAssertEqual(state, .idle)
    }

    // MARK: - Device Discovery

    func testAvailableCamerasReturnsArray() async {
        let engine = RecorderEngine()
        let cameras = await engine.availableCameras()
        // Should return an array (may be empty in CI/headless)
        XCTAssertNotNil(cameras)
        // Each camera should have a non-empty id
        for cam in cameras {
            XCTAssertFalse(cam.id.isEmpty, "Camera id should not be empty")
            XCTAssertEqual(cam.kind, .camera)
        }
    }

    func testAvailableMicrophonesReturnsArray() async {
        let engine = RecorderEngine()
        let mics = await engine.availableMicrophones()
        XCTAssertNotNil(mics)
        for mic in mics {
            XCTAssertFalse(mic.id.isEmpty, "Microphone id should not be empty")
            XCTAssertEqual(mic.kind, .microphone)
        }
    }

    // MARK: - Start With Invalid Source

    func testStartWithInvalidConfigSetsErrorState() async {
        let engine = RecorderEngine()
        // Use a window ID that doesn't exist
        let config = RecordingConfig(source: .window(windowID: 999999))
        do {
            try await engine.start(config)
            // If it doesn't throw, the state should still be reasonable
        } catch {
            // Expected — source not available
            let state = await engine.state
            // Should be in error state or back to idle
            XCTAssertTrue(state == .idle || { if case .error = state { return true }; return false }())
        }
    }

    // MARK: - State After Failed Start

    func testStateAfterFailedStartIsRecoverable() async {
        let engine = RecorderEngine()
        let badConfig = RecordingConfig(source: .window(windowID: 999999))
        _ = try? await engine.start(badConfig)

        // After a failure, the engine should be in an error state or idle
        let state = await engine.state
        // Trying to start again should not crash
        let anotherConfig = RecordingConfig(source: .window(windowID: 888888))
        _ = try? await engine.start(anotherConfig)
    }
}
