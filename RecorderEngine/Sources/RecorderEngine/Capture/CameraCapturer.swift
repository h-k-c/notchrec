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

    // MARK: - State

    private let onFrame: @Sendable (CVPixelBuffer, CMTime) -> Void

    /// Invoked (on an arbitrary queue) if the active camera is unplugged.
    var onDisconnect: (@Sendable () -> Void)?

    // Capture pipeline. All access is serialized through `stateQueue`.
    private let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let delivery = DispatchQueue(label: "com.videoloom.camera.delivery")
    private let stateQueue = DispatchQueue(label: "com.videoloom.camera.state")
    private var disconnectObserver: NSObjectProtocol?
    private var isRunning = false

    // MARK: - Lifecycle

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
        try stateQueue.sync {
            // If already running, tear down first so start is re-entrant.
            if isRunning { teardownLocked() }

            try ensureAuthorized()

            let device = try resolveDevice(deviceID)
            let input = try makeInput(for: device)

            session.beginConfiguration()
            guard session.canAddInput(input) else {
                session.commitConfiguration()
                throw CameraError.cannotAddInput
            }
            session.addInput(input)

            output.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: delivery)

            guard session.canAddOutput(output) else {
                session.commitConfiguration()
                throw CameraError.cannotAddOutput
            }
            session.addOutput(output)

            // Mirror the camera like a selfie view. A face bubble is expected to
            // read as a mirror (the way Loom / QuickTime / Photo Booth show it) —
            // that's what feels natural to the person on camera, even though text
            // behind them reads backwards.
            if let connection = output.connection(with: .video),
               connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }

            session.commitConfiguration()

            observeDisconnect(of: device)
            session.startRunning()
            isRunning = true
        }
    }

    /// Stop the session and release resources. Idempotent.
    func stop() {
        stateQueue.sync { teardownLocked() }
    }

    // MARK: - Private helpers (all called on `stateQueue`)

    /// Ensure the process is authorized for video capture, requesting access
    /// synchronously when the status is still undetermined.
    private func ensureAuthorized() throws {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return
        case .notDetermined:
            // `start` is already running on `stateQueue` (a serial queue that
            // cannot be the main thread), so a semaphore is safe here — we need
            // the TCC answer before we can wire the session.
            let semaphore = DispatchSemaphore(value: 0)
            var granted = false
            AVCaptureDevice.requestAccess(for: .video) { ok in
                granted = ok
                semaphore.signal()
            }
            semaphore.wait()
            if !granted { throw CameraError.accessDenied }
        default:
            throw CameraError.accessDenied
        }
    }

    /// Resolve the capture device by unique ID, or the system default when nil.
    private func resolveDevice(_ deviceID: String?) throws -> AVCaptureDevice {
        guard let deviceID else {
            guard let device = AVCaptureDevice.default(for: .video) else {
                throw CameraError.deviceNotFound(nil)
            }
            return device
        }

        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
            mediaType: .video,
            position: .unspecified
        )
        guard let device = discovery.devices.first(where: { $0.uniqueID == deviceID }) else {
            throw CameraError.deviceNotFound(deviceID)
        }
        return device
    }

    private func makeInput(for device: AVCaptureDevice) throws -> AVCaptureDeviceInput {
        do {
            return try AVCaptureDeviceInput(device: device)
        } catch {
            throw CameraError.cannotAddInput
        }
    }

    /// Watch for the active device being unplugged.
    private func observeDisconnect(of device: AVCaptureDevice) {
        disconnectObserver = NotificationCenter.default.addObserver(
            forName: AVCaptureDevice.wasDisconnectedNotification,
            object: device,
            queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            self.onDisconnect?()
            self.stop()
        }
    }

    /// Tear everything down. Must run on `stateQueue`; idempotent.
    private func teardownLocked() {
        if let observer = disconnectObserver {
            NotificationCenter.default.removeObserver(observer)
            disconnectObserver = nil
        }
        if session.isRunning {
            session.stopRunning()
        }
        session.beginConfiguration()
        for input in session.inputs { session.removeInput(input) }
        for out in session.outputs { session.removeOutput(out) }
        session.commitConfiguration()
        isRunning = false
    }
}

extension CameraCapturer: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        // Deliver synchronously; do not retain the buffer past this call.
        onFrame(pixelBuffer, pts)
    }
}
