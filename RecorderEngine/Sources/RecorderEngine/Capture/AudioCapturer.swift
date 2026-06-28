import AVFoundation
import CoreMedia

/// Captures microphone audio (`AVCaptureSession` → `AVCaptureAudioDataOutput`)
/// and delivers PCM sample buffers via `onSample` on its own delivery queue.
/// Mic only — system/desktop audio is captured separately via ScreenCaptureKit.
///
/// Contract (do not change without updating the engine):
/// - `init(onSample:)` stores the sink. The closure receives a `CMSampleBuffer`
///   of PCM audio with its presentation timestamp on the host clock.
/// - `start(deviceID:)` resolves the device (`nil` = system default audio input),
///   wires the session, and begins delivering buffers. Throws on failure.
/// - `stop()` tears the session down. Idempotent.
/// - On disconnect of the active device, invokes `onDisconnect` and stops.
final class AudioCapturer: NSObject, @unchecked Sendable {

    enum AudioError: Error, CustomStringConvertible {
        case deviceNotFound(String?)
        case cannotAddInput
        case cannotAddOutput
        case accessDenied

        var description: String {
            switch self {
            case .deviceNotFound(let id): return "Microphone not found: \(id ?? "default")"
            case .cannotAddInput: return "Could not add mic input to session"
            case .cannotAddOutput: return "Could not add audio output to session"
            case .accessDenied: return "Microphone access denied"
            }
        }
    }

    // MARK: - State

    private let onSample: @Sendable (CMSampleBuffer) -> Void

    /// Invoked (on an arbitrary queue) if the active microphone is unplugged.
    var onDisconnect: (@Sendable () -> Void)?

    // Capture pipeline. All access is serialized through `stateQueue`.
    private let session = AVCaptureSession()
    private let output = AVCaptureAudioDataOutput()
    private let delivery = DispatchQueue(label: "com.videoloom.audio.delivery")
    private let stateQueue = DispatchQueue(label: "com.videoloom.audio.state")
    private var disconnectObserver: NSObjectProtocol?
    private var isRunning = false

    // MARK: - Lifecycle

    init(onSample: @escaping @Sendable (CMSampleBuffer) -> Void) {
        self.onSample = onSample
        super.init()
    }

    /// Begin capturing from `deviceID` (nil = default microphone).
    /// - Implementation notes for the implementer:
    ///   - If `AVCaptureDevice.authorizationStatus(for: .audio)` is
    ///     `.notDetermined`, request access synchronously (a `DispatchSemaphore`
    ///     is acceptable); throw `.accessDenied` if not authorized.
    ///   - Resolve via `AVCaptureDevice.DiscoverySession` (deviceTypes
    ///     `[.microphone, .external]`, mediaType `.audio`); `nil` =
    ///     `AVCaptureDevice.default(for: .audio)`.
    ///   - Use `AVCaptureAudioDataOutput` with a dedicated serial delivery queue.
    ///   - In the delegate, forward the `CMSampleBuffer` to `onSample`. Do not
    ///     retain it past the call.
    ///   - Serialize session mutation on a private state queue (mirror
    ///     `CameraCapturer`); make `start` re-entrant and `stop` idempotent.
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
                throw AudioError.cannotAddInput
            }
            session.addInput(input)

            output.setSampleBufferDelegate(self, queue: delivery)

            guard session.canAddOutput(output) else {
                session.commitConfiguration()
                throw AudioError.cannotAddOutput
            }
            session.addOutput(output)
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

    /// Ensure the process is authorized for audio capture, requesting access
    /// synchronously when the status is still undetermined.
    private func ensureAuthorized() throws {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return
        case .notDetermined:
            // `start` is already running on `stateQueue` (a serial queue that
            // cannot be the main thread), so a semaphore is safe here — we need
            // the TCC answer before we can wire the session.
            let semaphore = DispatchSemaphore(value: 0)
            var granted = false
            AVCaptureDevice.requestAccess(for: .audio) { ok in
                granted = ok
                semaphore.signal()
            }
            semaphore.wait()
            if !granted { throw AudioError.accessDenied }
        default:
            throw AudioError.accessDenied
        }
    }

    /// Resolve the capture device by unique ID, or the system default when nil.
    private func resolveDevice(_ deviceID: String?) throws -> AVCaptureDevice {
        guard let deviceID else {
            guard let device = AVCaptureDevice.default(for: .audio) else {
                throw AudioError.deviceNotFound(nil)
            }
            return device
        }

        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone, .external],
            mediaType: .audio,
            position: .unspecified
        )
        guard let device = discovery.devices.first(where: { $0.uniqueID == deviceID }) else {
            throw AudioError.deviceNotFound(deviceID)
        }
        return device
    }

    private func makeInput(for device: AVCaptureDevice) throws -> AVCaptureDeviceInput {
        do {
            return try AVCaptureDeviceInput(device: device)
        } catch {
            throw AudioError.cannotAddInput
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

extension AudioCapturer: AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        // Deliver synchronously; do not retain the buffer past this call.
        onSample(sampleBuffer)
    }
}
