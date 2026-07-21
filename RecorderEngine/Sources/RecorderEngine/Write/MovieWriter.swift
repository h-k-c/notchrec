import AVFoundation
import CoreMedia

/// Wraps `AVAssetWriter` for a single video track. Thread-safe: all mutating
/// work runs on a private serial queue, so screen-capture callbacks (which
/// arrive on ScreenCaptureKit's own queue) can append frames directly.
///
/// P1 is video-only. Audio inputs are added in P3.
final class MovieWriter: @unchecked Sendable {

    // MARK: - Errors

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

    // MARK: - State

    let outputURL: URL
    private let outputWidth: Int
    private let outputHeight: Int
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

    // Pause support. AVAssetWriter can't pause, so we drop samples while paused
    // and shift later samples back by `timeOffset` to close the gap. Crucially the
    // gap is measured from the *video sample timestamps themselves* (not a host
    // clock), so it can't drift against the capture clock. Every track also has a
    // monotonic guard: a sample that isn't strictly after the last one appended to
    // that track is dropped rather than appended (an out-of-order append is what
    // pushes AVAssetWriter into the .failed state — the "status=3" save error).
    private var paused = false
    private var resumePending = false
    private var timeOffset: CMTime = .zero
    private var lastRawVideoPTS: CMTime = .invalid
    private var lastVideoOut: CMTime = .invalid
    private var lastMicOut: CMTime = .invalid
    private var lastSysOut: CMTime = .invalid

    // MARK: - Callbacks

    /// Called (on the writer queue) with the elapsed seconds whenever a frame
    /// is appended. Optional — the engine uses it to drive duration events.
    var onProgress: (@Sendable (TimeInterval) -> Void)?

    /// Called (on the writer queue) when AVAssetWriter transitions to .failed
    /// mid-recording. The engine should treat this like a stream error.
    var onWriterFailure: (@Sendable (Error) -> Void)?

    // MARK: - Init

    init(
        outputURL: URL,
        width: Int,
        height: Int,
        codec: VideoCodec,
        quality: VideoQuality = .balanced,
        fps: Int,
        microphoneEnabled: Bool = false,
        systemAudioEnabled: Bool = false
    ) throws {
        self.outputURL = outputURL
        self.outputWidth = width
        self.outputHeight = height

        try? FileManager.default.removeItem(at: outputURL)

        guard let writer = try? AVAssetWriter(outputURL: outputURL, fileType: .mp4) else {
            throw WriterError.cannotCreateWriter
        }
        self.writer = writer
        // NOTE: Do NOT set movieFragmentInterval. On macOS 26.x the OS-level
        // movie-fragment writer leaks internal resources and AVAssetWriter enters
        // .failed after ~10 fragments (AVFoundationErrorDomain -11800 / OSStatus
        // -16341). This was previously fixed in 46ef1e9 and accidentally re-added.

        let codecType: AVVideoCodecType = (codec == .hevc) ? .hevc : .h264
        let settings: [String: Any] = [
            AVVideoCodecKey: codecType,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            // Cap the bitrate so multi-hour recordings stay a sane size and the
            // encoder runs cooler; a keyframe every ~2s also bounds how much a
            // truncated fragment can lose.
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: Self.recommendedBitrate(width: width, height: height, fps: fps, codec: codec, quality: quality),
                AVVideoMaxKeyFrameIntervalKey: max(fps, 1) * 2,
                AVVideoExpectedSourceFrameRateKey: fps
            ],
            // Tag the track Display-P3 (P3 primaries, 709 transfer/matrix) — the
            // same combo macOS's own screen recordings use — so players render the
            // wide-gamut capture at full saturation instead of assuming sRGB.
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_P3_D65,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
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
        self.micInput = microphoneEnabled ? Self.makeAudioInput(addingTo: writer) : nil
        self.systemAudioInput = systemAudioEnabled ? Self.makeAudioInput(addingTo: writer) : nil
    }

    private static func makeAudioInput(addingTo writer: AVAssetWriter) -> AVAssetWriterInput? {
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: audioSampleRate,
            AVNumberOfChannelsKey: audioChannels,
            AVEncoderBitRateKey: audioBitRate
        ]
        let audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: settings)
        audioInput.expectsMediaDataInRealTime = true
        guard writer.canAdd(audioInput) else { return nil }
        writer.add(audioInput)
        return audioInput
    }

    // MARK: - Audio Constants

    private static let audioSampleRate:  Double = 48_000
    private static let audioChannels:    Int    = 2
    private static let audioBitRate:     Int    = 128_000

    // MARK: - Video Bitrate Constants

    private static let minVideoBitRate:  Double = 2_000_000
    private static let maxVideoBitRate:  Double = 80_000_000

    // MARK: - Append

    /// Target average bitrate from the output dimensions and frame rate, using a
    /// bits-per-pixel heuristic (HEVC is ~30% more efficient than H.264 at equal
    /// quality). Clamped to a sane floor/ceiling so tiny crops aren't starved and
    /// huge displays don't produce absurd files.
    static func recommendedBitrate(width: Int, height: Int, fps: Int, codec: VideoCodec, quality: VideoQuality = .balanced) -> Int {
        // HEVC is ~30% more efficient than H.264 at equal perceptual quality.
        let hevcDiscount: Double = (codec == .hevc) ? 0.7 : 1.0
        let raw = Double(width) * Double(height) * Double(max(fps, 1)) * quality.bitsPerPixel * hevcDiscount
        return Int(min(max(raw, minVideoBitRate), maxVideoBitRate))
    }

    /// Append one screen-capture video sample buffer (no-camera path). Safe to
    /// call from the capture queue. Starts the session lazily on the first frame.
    func appendVideo(_ sampleBuffer: CMSampleBuffer) {
        queue.async { [self] in
            guard CMSampleBufferDataIsReady(sampleBuffer),
                  CMSampleBufferGetImageBuffer(sampleBuffer) != nil else { return }
            let raw = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            guard let out = videoOut(forRaw: raw) else { return }
            guard startSessionIfNeeded(at: out), videoInput.isReadyForMoreMediaData else { return }
            let buffer = timeOffset == .zero ? sampleBuffer : retimed(sampleBuffer, by: timeOffset)
            guard let buffer else { return }
            videoInput.append(buffer)
            checkWriterHealth()
            lastVideoOut = out
            recordProgress(at: out)
        }
    }

    /// Append a composited frame (screen + circular camera bubble). Used when a
    /// camera is configured. `rawPTS` comes from the screen frame so the video
    /// timeline stays driven by the screen clock.
    func appendComposited(_ pixelBuffer: CVPixelBuffer, pts rawPTS: CMTime) {
        queue.async { [self] in
            guard let out = videoOut(forRaw: rawPTS) else { return }
            guard startSessionIfNeeded(at: out), videoInput.isReadyForMoreMediaData else { return }
            pixelAdaptor.append(pixelBuffer, withPresentationTime: out)
            checkWriterHealth()
            lastVideoOut = out
            recordProgress(at: out)
        }
    }

    func appendMicAudio(_ sampleBuffer: CMSampleBuffer) {
        queue.async { [self] in
            self.appendAudio(sampleBuffer, to: self.micInput, last: &self.lastMicOut)
        }
    }

    func appendSystemAudio(_ sampleBuffer: CMSampleBuffer) {
        queue.async { [self] in
            self.appendAudio(sampleBuffer, to: self.systemAudioInput, last: &self.lastSysOut)
        }
    }

    /// Shared audio append — must already be on `queue`. Applies the pause offset
    /// and a per-track monotonic guard.
    private func appendAudio(_ sampleBuffer: CMSampleBuffer, to input: AVAssetWriterInput?, last: inout CMTime) {
        guard let input, !paused, sessionStarted,
              CMSampleBufferDataIsReady(sampleBuffer),
              input.isReadyForMoreMediaData else { return }
        let out = CMSampleBufferGetPresentationTimeStamp(sampleBuffer) - timeOffset
        // Drop the sample rather than let an out-of-order PTS push the writer
        // into .failed (AVAssetWriter's monotonic-PTS requirement is per-track).
        if last.isValid, CMTimeCompare(out, last) <= 0 { return }   // drop out-of-order
        let buffer = timeOffset == .zero ? sampleBuffer : retimed(sampleBuffer, by: timeOffset)
        guard let buffer else { return }
        input.append(buffer)
        last = out
    }

    // MARK: - PTS Helpers

    /// Resolve a raw video PTS to its output PTS, applying the pause offset and a
    /// monotonic guard. Returns `nil` when the frame should be dropped (paused, or
    /// not strictly after the last frame). On the first frame after a resume the
    /// real paused gap — measured from the sample clock — is folded into
    /// `timeOffset`. Must run on `queue`.
    private func videoOut(forRaw raw: CMTime) -> CMTime? {
        if paused { return nil }
        if resumePending {
            // Compute the gap as the delta between the last raw PTS before pause
            // and the first raw PTS after resume. Using the sample clock (not wall
            // time) prevents drift if the capture pipeline stalls before delivering
            // the resume frame.
            if lastRawVideoPTS.isValid {
                timeOffset = timeOffset + (raw - lastRawVideoPTS)
            }
            resumePending = false
        }
        lastRawVideoPTS = raw
        let out = raw - timeOffset
        if lastVideoOut.isValid, CMTimeCompare(out, lastVideoOut) <= 0 { return nil }
        return out
    }

    // MARK: - Pause

    /// Pause or resume. Pausing drops samples; resuming defers the offset bump to
    /// the next video frame so the gap is measured from the sample timeline.
    func setPaused(_ shouldPause: Bool) {
        queue.async { [self] in
            if shouldPause, !paused {
                paused = true
            } else if !shouldPause, paused {
                paused = false
                resumePending = true
            }
        }
    }

    /// Copy a sample buffer with every timestamp shifted back by `offset`. Returns
    /// `nil` if the copy fails (caller drops the sample rather than write a wrong
    /// timestamp).
    private func retimed(_ sampleBuffer: CMSampleBuffer, by offset: CMTime) -> CMSampleBuffer? {
        var count: CMItemCount = 0
        guard CMSampleBufferGetSampleTimingInfoArray(sampleBuffer, entryCount: 0,
                                                     arrayToFill: nil, entriesNeededOut: &count) == noErr else {
            return nil
        }
        var timings = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: count)
        guard CMSampleBufferGetSampleTimingInfoArray(sampleBuffer, entryCount: count,
                                                     arrayToFill: &timings, entriesNeededOut: &count) == noErr else {
            return nil
        }
        for i in 0..<count {
            if timings[i].presentationTimeStamp.isValid {
                timings[i].presentationTimeStamp = timings[i].presentationTimeStamp - offset
            }
            if timings[i].decodeTimeStamp.isValid {
                timings[i].decodeTimeStamp = timings[i].decodeTimeStamp - offset
            }
        }
        var out: CMSampleBuffer?
        CMSampleBufferCreateCopyWithNewTiming(allocator: kCFAllocatorDefault,
                                              sampleBuffer: sampleBuffer,
                                              sampleTimingEntryCount: count,
                                              sampleTimingArray: &timings,
                                              sampleBufferOut: &out)
        return out
    }

    // MARK: - Session Helpers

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

    /// Detect AVAssetWriter failure immediately after an append so the engine
    /// can stop gracefully rather than silently dropping frames until finish().
    /// Must run on `queue`.
    private func checkWriterHealth() {
        guard writer.status == .failed else { return }
        let err = writer.error ?? WriterError.notWriting(writer.status)
        onWriterFailure?(err)
    }

    /// Track the latest PTS and report elapsed time. Must run on `queue`.
    private func recordProgress(at pts: CMTime) {
        lastPTS = pts
        if firstPTS.isValid {
            onProgress?(CMTimeGetSeconds(CMTimeSubtract(pts, firstPTS)))
        }
    }

    // MARK: - Finish

    /// Finalize the file. Returns the output URL on success.
    func finish() async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                // If no frames were ever appended (e.g. very short recording
                // where the capturer was stopped before the first frame arrived),
                // write a single blank frame so the file is valid.
                if !sessionStarted {
                    let blankDuration = CMTime(value: 1, timescale: 30)
                    guard writer.startWriting() else {
                        continuation.resume(throwing: WriterError.notWriting(writer.status))
                        return
                    }
                    writer.startSession(atSourceTime: .zero)
                    // Render a black frame at the output resolution.
                    let cw = outputWidth
                    let ch = outputHeight
                    if cw > 0, ch > 0, let blank = makeBlankFrame(width: cw, height: ch) {
                        pixelAdaptor.append(blank, withPresentationTime: .zero)
                    }
                    videoInput.markAsFinished()
                    micInput?.markAsFinished()
                    systemAudioInput?.markAsFinished()
                    writer.endSession(atSourceTime: blankDuration)
                    writer.finishWriting {
                        if self.writer.status == .completed {
                            continuation.resume(returning: self.outputURL)
                        } else {
                            continuation.resume(throwing: WriterError.notWriting(self.writer.status))
                        }
                    }
                    return
                }
                // Normal path: frames were written, finalize the session.
                // End at the real stop time (host clock), not the last changed
                // frame. Screen capture only emits frames when pixels change, so
                // a static tail would otherwise truncate the recording. Holding
                // the session open to "now" keeps the final frame visible and
                // makes the file duration match wall-clock time.
                if lastPTS.isValid {
                    // Host clock shifted by the total paused offset, to match the
                    // PTS timeline the samples were written on. Never before the
                    // last real frame.
                    let hostNow = CMClockGetTime(CMClockGetHostTimeClock()) - timeOffset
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

    /// Create a solid-black CVPixelBuffer at the given dimensions.
    private func makeBlankFrame(width: Int, height: Int) -> CVPixelBuffer? {
        let attrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:],
        ]
        var buffer: CVPixelBuffer?
        guard CVPixelBufferCreate(kCFAllocatorDefault, width, height,
                                  kCVPixelFormatType_32BGRA, attrs as CFDictionary,
                                  &buffer) == kCVReturnSuccess,
              let pixelBuffer = buffer else { return nil }
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        if let base = CVPixelBufferGetBaseAddress(pixelBuffer) {
            let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
            memset(base, 0, bytesPerRow * height)
        }
        CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
        return pixelBuffer
    }
}
