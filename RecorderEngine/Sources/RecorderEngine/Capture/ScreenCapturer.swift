import AVFoundation
import ScreenCaptureKit

/// Wraps an `SCStream` capturing a resolved source (display / window / app /
/// region). Delivers completed video frames to `onSample`, and optional
/// system-audio buffers to `onAudioSample`, on ScreenCaptureKit's queues.
///
/// Source selection and sizing live in `SourceResolver`; this type just
/// configures and drives the stream from a `SourceResolver.Resolved`.
final class ScreenCapturer: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {

    /// Number of frames SCStream may buffer before dropping. Enough headroom to
    /// absorb brief encoder stalls without over-allocating memory.
    private static let streamQueueDepth = 6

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

    /// Begin capturing a pre-resolved source. `onError` reports asynchronous
    /// stream failures.
    func start(
        resolved: SourceResolver.Resolved,
        fps: Int,
        showsCursor: Bool,
        captureSystemAudio: Bool = false,
        onError: @escaping @Sendable (Error) -> Void
    ) async throws {
        self.onStreamError = onError

        let config = SCStreamConfiguration()
        config.width = resolved.streamWidth
        config.height = resolved.streamHeight
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(max(fps, 1)))
        config.pixelFormat = kCVPixelFormatType_32BGRA
        // Capture in Display P3 so wide-gamut screen content keeps its
        // saturation; the writer tags the file P3 to match (untagged capture got
        // interpreted as sRGB/709 by players and looked washed out).
        config.colorSpaceName = CGColorSpace.displayP3
        config.showsCursor = showsCursor
        config.queueDepth = Self.streamQueueDepth
        if let sourceRect = resolved.sourceRect {
            config.sourceRect = sourceRect
        }
        if captureSystemAudio {
            config.capturesAudio = true
        }

        let stream = SCStream(filter: resolved.filter, configuration: config, delegate: self)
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
