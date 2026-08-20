import XCTest
import CoreMedia
import CoreVideo
@testable import RecorderEngine

/// Tests for Capture module error types and descriptions.
/// Hardware-dependent behavior is not tested here — only pure-logic surfaces.
final class CaptureTests: XCTestCase {

    // MARK: - AudioCapturer.AudioError

    func testAudioErrorDeviceNotFoundWithID() {
        let err = AudioCapturer.AudioError.deviceNotFound("abc-123")
        XCTAssertEqual(err.description, "Microphone not found: abc-123")
    }

    func testAudioErrorDeviceNotFoundDefault() {
        let err = AudioCapturer.AudioError.deviceNotFound(nil)
        XCTAssertEqual(err.description, "Microphone not found: default")
    }

    func testAudioErrorCannotAddInput() {
        let err = AudioCapturer.AudioError.cannotAddInput
        XCTAssertEqual(err.description, "Could not add mic input to session")
    }

    func testAudioErrorCannotAddOutput() {
        let err = AudioCapturer.AudioError.cannotAddOutput
        XCTAssertEqual(err.description, "Could not add audio output to session")
    }

    func testAudioErrorAccessDenied() {
        let err = AudioCapturer.AudioError.accessDenied
        XCTAssertEqual(err.description, "Microphone access denied")
    }

    // MARK: - CameraCapturer.CameraError

    func testCameraErrorDeviceNotFoundWithID() {
        let err = CameraCapturer.CameraError.deviceNotFound("cam-456")
        XCTAssertEqual(err.description, "Camera not found: cam-456")
    }

    func testCameraErrorDeviceNotFoundDefault() {
        let err = CameraCapturer.CameraError.deviceNotFound(nil)
        XCTAssertEqual(err.description, "Camera not found: default")
    }

    func testCameraErrorCannotAddInput() {
        let err = CameraCapturer.CameraError.cannotAddInput
        XCTAssertEqual(err.description, "Could not add camera input to session")
    }

    func testCameraErrorCannotAddOutput() {
        let err = CameraCapturer.CameraError.cannotAddOutput
        XCTAssertEqual(err.description, "Could not add video output to session")
    }

    func testCameraErrorAccessDenied() {
        let err = CameraCapturer.CameraError.accessDenied
        XCTAssertEqual(err.description, "Camera access denied")
    }

    // MARK: - AudioCapturer.Error as Swift.Error

    func testAudioErrorsConformToError() {
        let errors: [Error] = [
            AudioCapturer.AudioError.deviceNotFound("test"),
            AudioCapturer.AudioError.deviceNotFound(nil),
            AudioCapturer.AudioError.cannotAddInput,
            AudioCapturer.AudioError.cannotAddOutput,
            AudioCapturer.AudioError.accessDenied
        ]
        for error in errors {
            XCTAssertTrue(error is AudioCapturer.AudioError)
        }
    }

    // MARK: - CameraCapturer.Error as Swift.Error

    func testCameraErrorsConformToError() {
        let errors: [Error] = [
            CameraCapturer.CameraError.deviceNotFound("test"),
            CameraCapturer.CameraError.deviceNotFound(nil),
            CameraCapturer.CameraError.cannotAddInput,
            CameraCapturer.CameraError.cannotAddOutput,
            CameraCapturer.CameraError.accessDenied
        ]
        for error in errors {
            XCTAssertTrue(error is CameraCapturer.CameraError)
        }
    }

    // MARK: - ScreenCapturer init

    func testScreenCapturerInitWithBothCallbacks() {
        // Verify ScreenCapturer can be initialized with both callbacks
        let capturer = ScreenCapturer(
            onSample: { _ in },
            onAudioSample: { _ in }
        )
        XCTAssertNotNil(capturer)
    }

    func testScreenCapturerInitWithoutAudioCallback() {
        let capturer = ScreenCapturer(onSample: { _ in })
        XCTAssertNotNil(capturer)
    }
}
