import AVFoundation
import CoreMedia
import Foundation
import ImageIO
import ScreenCaptureKit
import UniformTypeIdentifiers

/// Public facade. Pure logic — no SwiftUI / AppKit dependency, so the menu-bar
/// app, settings window and PingIsland plugin can all drive the same engine.
///
/// P1 scope: capture a full display to an `.mp4`. Camera (P2), audio (P3) and
/// source filtering (P4) extend `start` without changing this surface.
public actor RecorderEngine {

    // MARK: - State

    public private(set) var state: RecorderState = .idle

    private var capturer: ScreenCapturer?
    private var cameraCapturer: CameraCapturer?
    private var audioCapturer: AudioCapturer?
    private var writer: MovieWriter?
    private var outputURL: URL?
    /// The resolved capture source kept for the duration of the recording, so a
    /// screenshot can reuse the exact same content filter (and crop).
    private var resolved: SourceResolver.Resolved?

    // MARK: - Duration & Disk

    private var durationTicker: Task<Void, Never>?
    private var diskMonitor: Task<Void, Never>?
    /// So the `.lowDiskSpace` warning is emitted once, not every poll.
    private var lowDiskWarned = false
    private var recordingStart: Date?

    // Pause bookkeeping for the wall-clock duration ticker.
    // These three work together: `pausedWall` accumulates completed pause
    // intervals; `pauseWallStart` measures the current (in-progress) one.
    private var paused = false
    private var pauseWallStart: Date?
    private var pausedWall: TimeInterval = 0

    // MARK: - Events

    private var eventContinuations: [UUID: AsyncStream<RecorderEvent>.Continuation] = [:]

    public init() {}

    // MARK: - Device discovery

    /// Cameras available for the bubble overlay (default device first).
    public nonisolated func availableCameras() -> [DeviceInfo] {
        DeviceCatalog.cameras()
    }

    /// Observe hot-plug events. The callback fires on the main queue with the
    /// refreshed catalog whenever a device connects or disconnects.
    /// Returns an opaque token; pass it to `stopObservingDevices(_:)` to cancel.
    public nonisolated func observeDevices(
        _ onChange: @escaping @Sendable ([DeviceInfo], [DeviceInfo]) -> Void
    ) -> NSObjectProtocol {
        DeviceCatalog.shared.startObserving { catalog in
            onChange(catalog.cameras, catalog.microphones)
        }
    }

    /// Cancel a device-observation subscription previously started with `observeDevices`.
    public nonisolated func stopObservingDevices(_ token: NSObjectProtocol) {
        DeviceCatalog.shared.stopObserving(token)
    }

    /// Microphones available for audio capture (P3), incl. iPhone via Continuity.
    public nonisolated func availableMicrophones() -> [DeviceInfo] {
        DeviceCatalog.microphones()
    }

    /// Capturable displays (P4), main display first.
    public nonisolated func availableDisplays() async throws -> [DisplayInfo] {
        try await SourceCatalog.displays()
    }

    /// On-screen windows that can be captured (P4), largest/most-relevant first.
    public nonisolated func availableWindows() async throws -> [WindowInfo] {
        try await SourceCatalog.windows()
    }

    /// Applications with at least one capturable on-screen window (P4).
    public nonisolated func availableApplications() async throws -> [AppInfo] {
        try await SourceCatalog.applications()
    }

    // MARK: - Events

    /// A fresh event stream. Multiple subscribers are supported.
    public func events() -> AsyncStream<RecorderEvent> {
        AsyncStream { continuation in
            let id = UUID()
            eventContinuations[id] = continuation
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeContinuation(id) }
            }
        }
    }

    private func removeContinuation(_ id: UUID) {
        eventContinuations[id] = nil
    }

    private func emit(_ event: RecorderEvent) {
        for continuation in eventContinuations.values {
            continuation.yield(event)
        }
    }

    private func setState(_ newState: RecorderState) {
        state = newState
        emit(.stateChanged(newState))
    }

    // MARK: - Recording Control

    public func start(_ config: RecordingConfig) async throws {
        guard state == .idle || isErrorState else {
            return
        }
        setState(.preparing)

        do {
            // Resolve the capture source (display / window / app / region) into a
            // concrete content filter + output size before wiring the pipeline.
            let resolved = try await SourceResolver.resolve(
                config.source, resolution: config.resolution
            )
            let w = resolved.width
            let h = resolved.height
            let url = config.makeOutputURL()
            let writer = try MovieWriter(
                outputURL: url, width: w, height: h, codec: config.codec,
                quality: config.quality, fps: config.fps,
                microphoneEnabled: config.microphone != nil,
                systemAudioEnabled: config.captureSystemAudio
            )

            // Optional camera-bubble pipeline. When a camera is configured we
            // composite screen + circular camera per screen frame; otherwise the
            // screen sample buffers go straight to the writer (cheaper path).
            // However, when a sourceRect is present (e.g. .application mode),
            // we always need the compositor to crop the full-display frames
            // down to the app's window bounding box.
            let needsCrop = resolved.sourceRect != nil
            var compositor: FrameCompositor?
            var relay: CameraFrameRelay?
            var camera: CameraCapturer?
            if config.camera != nil || needsCrop {
                let cropOutputSize: CGSize
                if needsCrop, let sr = resolved.sourceRect {
                    let cw = Int(sr.width.rounded())
                    let ch = Int(sr.height.rounded())
                    cropOutputSize = CGSize(width: max(2, cw - (cw % 2)), height: max(2, ch - (ch % 2)))
                } else {
                    cropOutputSize = CGSize(width: w, height: h)
                }
                let frameCompositor = FrameCompositor(outputSize: cropOutputSize)
                let frameRelay = CameraFrameRelay()
                if config.camera != nil {
                    let cameraCapturer = CameraCapturer { [frameRelay] pixelBuffer, _ in
                        frameRelay.update(pixelBuffer)
                    }
                    // If the camera unplugs mid-recording, degrade to screen-only
                    // rather than freezing on the last camera frame.
                    cameraCapturer.onDisconnect = { [frameRelay] in frameRelay.clear() }
                    try cameraCapturer.start(deviceID: config.camera?.id)
                    camera = cameraCapturer
                }
                relay = frameRelay
                compositor = frameCompositor
            }

            // Microphone track (P3). Independent of the screen/camera path.
            var mic: AudioCapturer?
            if config.microphone != nil {
                let micCapturer = AudioCapturer { [writer] sampleBuffer in
                    writer.appendMicAudio(sampleBuffer)
                }
                try micCapturer.start(deviceID: config.microphone?.id)
                mic = micCapturer
            }

            let bubble = config.cameraBubble
            let cropRect = resolved.sourceRect
            let onSample: @Sendable (CMSampleBuffer) -> Void = { [writer, compositor, relay, bubble, cropRect] sampleBuffer in
                if let compositor, let relay {
                    guard let screen = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
                    let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
                    if let composited = compositor.composite(
                        screen: screen, camera: relay.current(), layout: bubble,
                        cropRect: cropRect
                    ) {
                        writer.appendComposited(composited, pts: pts)
                    }
                } else {
                    writer.appendVideo(sampleBuffer)
                }
            }
            var onAudioSample: (@Sendable (CMSampleBuffer) -> Void)?
            if config.captureSystemAudio {
                onAudioSample = { [writer] sampleBuffer in writer.appendSystemAudio(sampleBuffer) }
            }
            let capturer = ScreenCapturer(onSample: onSample, onAudioSample: onAudioSample)

            try await capturer.start(
                resolved: resolved,
                fps: config.fps,
                showsCursor: config.showsCursor,
                captureSystemAudio: config.captureSystemAudio,
                onError: { [weak self] error in
                    Task { await self?.handleStreamError(error) }
                }
            )

            writer.onWriterFailure = { [weak self] error in
                Task { await self?.handleStreamError(error) }
            }
            self.writer = writer
            self.audioCapturer = mic
            self.capturer = capturer
            self.cameraCapturer = camera
            self.outputURL = url
            self.resolved = resolved

            startDurationTicker()
            startDiskMonitor()
            setState(.recording)
        } catch {
            await teardown()
            let message = String(describing: error)
            setState(.error(message))
            emit(.failed(message))
            throw error
        }
    }

    @discardableResult
    public func stop() async throws -> URL {
        guard state == .recording else {
            throw RecorderEngineError.notRecording
        }
        setState(.stopping)
        durationTicker?.cancel()
        durationTicker = nil
        cameraCapturer?.stop()
        audioCapturer?.stop()

        do {
            try await capturer?.stop()
            guard let writer else {
                throw RecorderEngineError.writerFailed(
                    NSError(domain: "RecorderEngine", code: 3,
                            userInfo: [NSLocalizedDescriptionKey: "No active writer"])
                )
            }
            let url: URL
            do {
                url = try await writer.finish()
            } catch {
                throw RecorderEngineError.writerFailed(error)
            }
            await teardown()
            setState(.idle)
            emit(.finished(url))
            return url
        } catch {
            await teardown()
            let message = String(describing: error)
            setState(.error(message))
            emit(.failed(message))
            throw error
        }
    }

    // MARK: - Screenshot

    /// Capture a still of the *currently recording* source (same content filter,
    /// same crop) and write it as a PNG alongside the recording. Returns the file
    /// URL. Only valid while recording.
    public func screenshot() async throws -> URL {
        guard state == .recording, let resolved, let outputURL else {
            throw RecorderEngineError.notRecording
        }
        let config = SCStreamConfiguration()
        config.width = resolved.width
        config.height = resolved.height
        if let rect = resolved.sourceRect { config.sourceRect = rect }

        let image = try await SCScreenshotManager.captureImage(
            contentFilter: resolved.filter, configuration: config
        )
        let dir = outputURL.deletingLastPathComponent()
        let stamp = Self.shotFormatter.string(from: Date())
        let url = dir.appendingPathComponent("VideoLoom-Shot-\(stamp).png")
        try Self.writePNG(image, to: url)
        return url
    }

    private static let shotFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f
    }()

    private static func writePNG(_ image: CGImage, to url: URL) throws {
        guard let dest = CGImageDestinationCreateWithURL(
            url as CFURL, UTType.png.identifier as CFString, 1, nil
        ) else {
            throw RecorderEngineError.captureFailed(
                NSError(domain: "RecorderEngine", code: 5,
                        userInfo: [NSLocalizedDescriptionKey: "Couldn't create PNG"])
            )
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw RecorderEngineError.captureFailed(
                NSError(domain: "RecorderEngine", code: 6,
                        userInfo: [NSLocalizedDescriptionKey: "Couldn't write PNG"])
            )
        }
    }

    // MARK: - Error Handling

    private var isErrorState: Bool {
        if case .error = state { return true }
        return false
    }

    private func handleStreamError(_ error: Error) async {
        guard state == .recording else { return }
        let e = error as NSError
        let detail = "domain=\(e.domain) code=\(e.code) \(e.localizedDescription)"
        // Write full error diagnostics to /tmp so we can identify the real cause.
        let dump = """
            [VideoLoom] Capture stopped at \(Date())
            Error:   \(e.domain) code=\(e.code)
            Desc:    \(e.localizedDescription)
            Reason:  \(e.localizedFailureReason ?? "—")
            Info:    \(e.userInfo)
            """
        try? dump.write(to: URL(fileURLWithPath: "/tmp/videoloom-crash.log"), atomically: true, encoding: .utf8)
        let message = "Capture stopped: \(detail)"
        durationTicker?.cancel()
        durationTicker = nil
        cameraCapturer?.stop()
        audioCapturer?.stop()
        try? await capturer?.stop()
        if let writer { _ = try? await writer.finish() }
        await teardown()
        setState(.error(message))
        emit(.failed(message))
    }

    // MARK: - Timing Constants

    private static let durationTickNanoseconds: UInt64  = 500_000_000   // 0.5 s
    private static let diskPollNanoseconds:     UInt64  = 5_000_000_000 // 5 s

    // MARK: - Duration & Disk Monitoring

    /// Poll free disk space every 5 s while recording. Warn once at the 2 GB
    /// threshold; below the 500 MB floor, auto-stop so the (fragmented, playable)
    /// file is finalized before a full disk can fail a write.
    private func startDiskMonitor() {
        lowDiskWarned = false
        diskMonitor = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: Self.diskPollNanoseconds)
                if Task.isCancelled { break }
                guard let self else { break }
                await self.checkDiskSpace()
            }
        }
    }

    private func checkDiskSpace() async {
        guard state == .recording, let url = outputURL,
              let free = DiskSpaceMonitor.availableBytes(at: url) else { return }
        if free < DiskSpaceMonitor.criticalThreshold {
            emit(.lowDiskSpace(bytesFree: free))
            _ = try? await stop()          // finalize now; file is safe (fragmented)
        } else if free < DiskSpaceMonitor.warningThreshold, !lowDiskWarned {
            lowDiskWarned = true
            emit(.lowDiskSpace(bytesFree: free))
        }
    }

    private func startDurationTicker() {
        recordingStart = Date()
        durationTicker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: Self.durationTickNanoseconds)
                if Task.isCancelled { break }
                await self?.tickDuration()
            }
        }
    }

    private func tickDuration() {
        emit(.durationUpdated(currentElapsed()))
    }

    /// Wall-clock seconds actually recorded — total minus all paused time
    /// (including the in-progress pause), so the timer freezes while paused.
    private func currentElapsed() -> TimeInterval {
        guard let recordingStart else { return 0 }
        let total = Date().timeIntervalSince(recordingStart)
        let pausedNow = paused ? (pauseWallStart.map { Date().timeIntervalSince($0) } ?? 0) : 0
        return max(0, total - pausedWall - pausedNow)
    }

    // MARK: - Pause / Resume

    public func pause() {
        guard state == .recording, !paused else { return }
        paused = true
        pauseWallStart = Date()
        writer?.setPaused(true)
        emit(.durationUpdated(currentElapsed()))   // freeze the displayed timer now
    }

    public func resume() {
        guard state == .recording, paused else { return }
        // Accumulate this pause interval into the running total before clearing
        // the start marker, so currentElapsed() never double-counts it.
        if let start = pauseWallStart { pausedWall += Date().timeIntervalSince(start) }
        pauseWallStart = nil
        paused = false
        writer?.setPaused(false)
    }

    private func teardown() async {
        capturer = nil
        cameraCapturer = nil
        audioCapturer = nil
        writer = nil
        outputURL = nil
        resolved = nil
        paused = false
        pauseWallStart = nil
        pausedWall = 0
        recordingStart = nil
        durationTicker?.cancel()
        durationTicker = nil
        diskMonitor?.cancel()
        diskMonitor = nil
    }
}
