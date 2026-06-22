import AVFoundation
import CoreMedia

/// Wraps `AVAssetWriter` for a single video track. Thread-safe: all mutating
/// work runs on a private serial queue, so screen-capture callbacks (which
/// arrive on ScreenCaptureKit's own queue) can append frames directly.
///
/// P1 is video-only. Audio inputs are added in P3.
final class MovieWriter: @unchecked Sendable {

    enum WriterError: Error, CustomStringConvertible {
        case cannotCreateWriter
        case cannotAddVideoInput
        case notWriting(AVAssetWriter.Status)

        var description: String {
            switch self {
            case .cannotCreateWriter: return "Failed to create AVAssetWriter"
            case .cannotAddVideoInput: return "Failed to add video input"
            case .notWriting(let s): return "Writer not in writing state (status=\(s.rawValue))"
            }
        }
    }

    let outputURL: URL
    private let writer: AVAssetWriter
    private let videoInput: AVAssetWriterInput
    /// Used for the composited-frame path (camera bubble burned in); the no-
    /// camera path appends `CMSampleBuffer`s straight from screen capture.
    private let pixelAdaptor: AVAssetWriterInputPixelBufferAdaptor
    /// Optional audio tracks. Mic and system audio are kept as separate tracks
    /// (no real-time mixing in v1); both are preserved losslessly.
    private let micInput: AVAssetWriterInput?
    private let systemAudioInput: AVAssetWriterInput?
    private let queue = DispatchQueue(label: "com.auralink.recorder.writer")

    private var sessionStarted = false
    private var firstPTS: CMTime = .invalid
    private var lastPTS: CMTime = .invalid

    /// Called (on the writer queue) with the elapsed seconds whenever a frame
    /// is appended. Optional — the engine uses it to drive duration events.
    var onProgress: (@Sendable (TimeInterval) -> Void)?

    init(
        outputURL: URL,
        width: Int,
        height: Int,
        codec: VideoCodec,
        fps: Int,
        microphoneEnabled: Bool = false,
        systemAudioEnabled: Bool = false
    ) throws {
        self.outputURL = outputURL

        try? FileManager.default.removeItem(at: outputURL)

        guard let writer = try? AVAssetWriter(outputURL: outputURL, fileType: .mp4) else {
            throw WriterError.cannotCreateWriter
        }
        self.writer = writer

        // Write the moov atom incrementally as ~6s movie fragments instead of
        // only at finish(). For long recordings this means a crash / power loss
        // leaves a *playable* file (everything up to the last flushed fragment)
        // rather than a 0-byte, never-finalized stub. Must be set before
        // startWriting().
        writer.movieFragmentInterval = CMTime(seconds: 6, preferredTimescale: 600)

        let codecType: AVVideoCodecType = (codec == .hevc) ? .hevc : .h264
        let settings: [String: Any] = [
            AVVideoCodecKey: codecType,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            // Cap the bitrate so multi-hour recordings stay a sane size and the
            // encoder runs cooler; a keyframe every ~2s also bounds how much a
            // truncated fragment can lose.
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: Self.recommendedBitrate(width: width, height: height, fps: fps, codec: codec),
                AVVideoMaxKeyFrameIntervalKey: max(fps, 1) * 2,
                AVVideoExpectedSourceFrameRateKey: fps
            ]
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = true
        self.videoInput = input

        let adaptorAttributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height
        ]
        self.pixelAdaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: adaptorAttributes
        )

        guard writer.canAdd(input) else { throw WriterError.cannotAddVideoInput }
        writer.add(input)

        // Audio tracks (AAC). The encoder resamples whatever PCM the sources
        // deliver (mic 44.1/48k, system 48k) to this target format.
        func makeAudioInput() -> AVAssetWriterInput? {
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 48_000,
                AVNumberOfChannelsKey: 2,
                AVEncoderBitRateKey: 128_000
            ]
            let audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: settings)
            audioInput.expectsMediaDataInRealTime = true
            guard writer.canAdd(audioInput) else { return nil }
            writer.add(audioInput)
            return audioInput
        }
        self.micInput = microphoneEnabled ? makeAudioInput() : nil
        self.systemAudioInput = systemAudioEnabled ? makeAudioInput() : nil
    }

    /// Target average bitrate from the output dimensions and frame rate, using a
    /// bits-per-pixel heuristic (HEVC is ~30% more efficient than H.264 at equal
    /// quality). Clamped to a sane floor/ceiling so tiny crops aren't starved and
    /// huge displays don't produce absurd files.
    private static func recommendedBitrate(width: Int, height: Int, fps: Int, codec: VideoCodec) -> Int {
        let bitsPerPixel: Double = (codec == .hevc) ? 0.07 : 0.10
        let raw = Double(width) * Double(height) * Double(max(fps, 1)) * bitsPerPixel
        return Int(min(max(raw, 2_000_000), 80_000_000))
    }

    /// Append one screen-capture video sample buffer (no-camera path). Safe to
    /// call from the capture queue. Starts the session lazily on the first frame.
    func appendVideo(_ sampleBuffer: CMSampleBuffer) {
        queue.async { [self] in
            guard CMSampleBufferDataIsReady(sampleBuffer),
                  CMSampleBufferGetImageBuffer(sampleBuffer) != nil else { return }
            let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            guard startSessionIfNeeded(at: pts), videoInput.isReadyForMoreMediaData else { return }
            videoInput.append(sampleBuffer)
            recordProgress(at: pts)
        }
    }

    /// Append a composited frame (screen + circular camera bubble). Used when a
    /// camera is configured. `pts` must come from the screen frame so the video
    /// timeline stays driven by the screen clock.
    func appendComposited(_ pixelBuffer: CVPixelBuffer, pts: CMTime) {
        queue.async { [self] in
            guard startSessionIfNeeded(at: pts), videoInput.isReadyForMoreMediaData else { return }
            pixelAdaptor.append(pixelBuffer, withPresentationTime: pts)
            recordProgress(at: pts)
        }
    }

    /// Append a microphone PCM sample buffer. Audio never starts the session
    /// (video drives the timeline); buffers before the first video frame are
    /// dropped.
    func appendMicAudio(_ sampleBuffer: CMSampleBuffer) {
        appendAudio(sampleBuffer, to: micInput)
    }

    /// Append a system/desktop-audio PCM sample buffer.
    func appendSystemAudio(_ sampleBuffer: CMSampleBuffer) {
        appendAudio(sampleBuffer, to: systemAudioInput)
    }

    private func appendAudio(_ sampleBuffer: CMSampleBuffer, to input: AVAssetWriterInput?) {
        guard let input else { return }
        queue.async { [self] in
            guard sessionStarted,
                  CMSampleBufferDataIsReady(sampleBuffer),
                  input.isReadyForMoreMediaData else { return }
            input.append(sampleBuffer)
        }
    }

    /// Lazily begin the writing session on the first frame. Must run on `queue`.
    private func startSessionIfNeeded(at pts: CMTime) -> Bool {
        if !sessionStarted {
            guard writer.startWriting() else { return false }
            writer.startSession(atSourceTime: pts)
            sessionStarted = true
            firstPTS = pts
        }
        return true
    }

    /// Track the latest PTS and report elapsed time. Must run on `queue`.
    private func recordProgress(at pts: CMTime) {
        lastPTS = pts
        if firstPTS.isValid {
            onProgress?(CMTimeGetSeconds(CMTimeSubtract(pts, firstPTS)))
        }
    }

    /// Finalize the file. Returns the output URL on success.
    func finish() async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                guard sessionStarted else {
                    continuation.resume(throwing: WriterError.notWriting(writer.status))
                    return
                }
                // End at the real stop time (host clock), not the last changed
                // frame. Screen capture only emits frames when pixels change, so
                // a static tail would otherwise truncate the recording. Holding
                // the session open to "now" keeps the final frame visible and
                // makes the file duration match wall-clock time.
                if lastPTS.isValid {
                    let hostNow = CMClockGetTime(CMClockGetHostTimeClock())
                    let endTime = (CMTimeCompare(hostNow, lastPTS) > 0) ? hostNow : lastPTS
                    writer.endSession(atSourceTime: endTime)
                }
                videoInput.markAsFinished()
                micInput?.markAsFinished()
                systemAudioInput?.markAsFinished()
                writer.finishWriting {
                    if self.writer.status == .completed {
                        continuation.resume(returning: self.outputURL)
                    } else {
                        let message = self.writer.error?.localizedDescription
                            ?? "Writer finished with status \(self.writer.status.rawValue)"
                        continuation.resume(throwing: WriterError.notWriting(self.writer.status))
                        _ = message
                    }
                }
            }
        }
    }
}
