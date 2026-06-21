import AVFoundation
import ScreenCaptureKit

/// Wraps an `SCStream` capturing a single display. Delivers completed video
/// frames to `onSample` on ScreenCaptureKit's delivery queue.
///
/// P1: full display only, video only (`capturesAudio` stays off until P3).
final class ScreenCapturer: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {

    enum CaptureError: Error, CustomStringConvertible {
        case displayNotFound(CGDirectDisplayID)
        case noDisplayMode(CGDirectDisplayID)

        var description: String {
            switch self {
            case .displayNotFound(let id): return "Display \(id) not found among shareable content"
            case .noDisplayMode(let id): return "Could not read display mode for \(id)"
            }
        }
    }

    /// Resolved output pixel dimensions, set once `start` configures the stream.
    private(set) var outputWidth = 0
    private(set) var outputHeight = 0

    private var stream: SCStream?
    private let sampleQueue = DispatchQueue(label: "com.auralink.recorder.capture")
    private let audioQueue = DispatchQueue(label: "com.auralink.recorder.capture.audio")
    private let onSample: @Sendable (CMSampleBuffer) -> Void
    /// System/desktop audio sink (P3). `nil` = system audio not captured.
    private let onAudioSample: (@Sendable (CMSampleBuffer) -> Void)?
    private var onStreamError: (@Sendable (Error) -> Void)?
    /// Touched only on `sampleQueue` (serial), so a plain Bool is safe.
    private var hasSeededFirstFrame = false

    init(
        onSample: @escaping @Sendable (CMSampleBuffer) -> Void,
        onAudioSample: (@Sendable (CMSampleBuffer) -> Void)? = nil
    ) {
        self.onSample = onSample
        self.onAudioSample = onAudioSample
    }

    /// Computes output dimensions for a display under the given resolution policy.
    /// Returns even numbers (H.264 requires even width/height).
    static func outputDimensions(
        displayID: CGDirectDisplayID,
        policy: ResolutionPolicy
    ) throws -> (width: Int, height: Int) {
        guard let mode = CGDisplayCopyDisplayMode(displayID) else {
            throw CaptureError.noDisplayMode(displayID)
        }
        let nativeW = mode.pixelWidth
        let nativeH = mode.pixelHeight

        let (w, h): (Int, Int)
        switch policy {
        case .native:
            (w, h) = (nativeW, nativeH)
        case .scale(let factor):
            let clamped = min(max(factor, 0.1), 1.0)
            (w, h) = (Int(Double(nativeW) * clamped), Int(Double(nativeH) * clamped))
        case .fixed(let fw, let fh):
            (w, h) = (fw, fh)
        }
        return (w - (w % 2), h - (h % 2))
    }

    /// Begin capturing. `onError` reports asynchronous stream failures.
    func start(
        displayID: CGDirectDisplayID,
        fps: Int,
        resolution: ResolutionPolicy,
        showsCursor: Bool,
        captureSystemAudio: Bool = false,
        onError: @escaping @Sendable (Error) -> Void
    ) async throws {
        self.onStreamError = onError

        let content = try await SCShareableContent.excludingDesktopWindows(
            false, onScreenWindowsOnly: false
        )
        guard let scDisplay = content.displays.first(where: { $0.displayID == displayID }) else {
            throw CaptureError.displayNotFound(displayID)
        }

        let (w, h) = try Self.outputDimensions(displayID: displayID, policy: resolution)
        outputWidth = w
        outputHeight = h

        let filter = SCContentFilter(display: scDisplay, excludingWindows: [])

        let config = SCStreamConfiguration()
        config.width = w
        config.height = h
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(max(fps, 1)))
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = showsCursor
        config.queueDepth = 6
        if captureSystemAudio {
            config.capturesAudio = true
        }

        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: sampleQueue)
        if captureSystemAudio {
            try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: audioQueue)
        }
        try await stream.startCapture()
        self.stream = stream
    }

    func stop() async throws {
        guard let stream else { return }
        try await stream.stopCapture()
        self.stream = nil
    }

    // MARK: - SCStreamOutput

    func stream(
        _ stream: SCStream,
        didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
        of type: SCStreamOutputType
    ) {
        // System/desktop audio (delivered on `audioQueue`).
        if type == .audio {
            guard sampleBuffer.isValid, CMSampleBufferDataIsReady(sampleBuffer) else { return }
            onAudioSample?(sampleBuffer)
            return
        }

        guard type == .screen, sampleBuffer.isValid,
              CMSampleBufferGetImageBuffer(sampleBuffer) != nil else { return }

        // Seed the session with the very first frame that carries an image,
        // regardless of its change-status, so recording starts immediately at
        // the current screen content even if nothing is moving yet.
        if !hasSeededFirstFrame {
            hasSeededFirstFrame = true
            onSample(sampleBuffer)
            return
        }

        // Afterwards only forward frames whose pixels actually changed.
        guard
            let attachmentsArray = CMSampleBufferGetSampleAttachmentsArray(
                sampleBuffer, createIfNecessary: false
            ) as? [[SCStreamFrameInfo: Any]],
            let attachments = attachmentsArray.first,
            let statusRaw = attachments[.status] as? Int,
            let status = SCFrameStatus(rawValue: statusRaw),
            status == .complete
        else { return }

        onSample(sampleBuffer)
    }

    // MARK: - SCStreamDelegate

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        onStreamError?(error)
    }
}
