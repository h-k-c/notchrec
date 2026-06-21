import AVFoundation
import CoreMedia
import CoreVideo

/// Captures video frames from a camera (`AVCaptureSession` →
/// `AVCaptureVideoDataOutput`) and delivers them via `onFrame` on its own
/// delivery queue. Video only — no audio, no UI.
///
/// Contract (do not change without updating the engine):
/// - `init(onFrame:)` stores the sink. The closure receives a `CVPixelBuffer`
///   (BGRA preferred) and the frame's presentation timestamp on the host clock
///   so the compositor can align it against screen frames.
/// - `start(deviceID:)` resolves the device (`nil` = system default camera),
///   wires the session, and begins delivering frames. Throws on failure.
/// - `stop()` tears the session down. Safe to call when not running.
/// - Handles device disconnect (`AVCaptureDevice.wasDisconnectedNotification`)
///   by invoking `onDisconnect` (if set) and stopping cleanly.
final class CameraCapturer: NSObject, @unchecked Sendable {

    enum CameraError: Error, CustomStringConvertible {
        case deviceNotFound(String?)
        case cannotAddInput
        case cannotAddOutput
        case accessDenied

        var description: String {
            switch self {
            case .deviceNotFound(let id): return "Camera not found: \(id ?? "default")"
            case .cannotAddInput: return "Could not add camera input to session"
            case .cannotAddOutput: return "Could not add video output to session"
            case .accessDenied: return "Camera access denied"
            }
        }
    }

    private let onFrame: @Sendable (CVPixelBuffer, CMTime) -> Void

    /// Invoked (on an arbitrary queue) if the active camera is unplugged.
    var onDisconnect: (@Sendable () -> Void)?

    init(onFrame: @escaping @Sendable (CVPixelBuffer, CMTime) -> Void) {
        self.onFrame = onFrame
        super.init()
    }

    /// Begin capturing from `deviceID` (nil = default camera).
    /// - Implementation notes for the implementer:
    ///   - Request authorization via `AVCaptureDevice.requestAccess(for: .video)`
    ///     if status is `.notDetermined`; throw `.accessDenied` if not authorized.
    ///   - Resolve device via `AVCaptureDevice.DiscoverySession` (deviceTypes
    ///     incl. `.builtInWideAngleCamera`, `.external`, `.continuityCamera`).
    ///   - Configure `AVCaptureVideoDataOutput` with
    ///     `kCVPixelFormatType_32BGRA`, `alwaysDiscardsLateVideoFrames = true`,
    ///     a dedicated serial delivery queue.
    ///   - In the sample delegate, pull the `CVPixelBuffer` and PTS and call
    ///     `onFrame`. Forward `onFrame` exactly — do not retain buffers.
    func start(deviceID: String?) throws {
        // TODO(agent): implement per the contract above.
        throw CameraError.deviceNotFound(deviceID)
    }

    /// Stop the session and release resources. Idempotent.
    func stop() {
        // TODO(agent): implement.
    }
}
