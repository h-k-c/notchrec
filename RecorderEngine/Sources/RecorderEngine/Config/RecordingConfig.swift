import Foundation

public enum VideoCodec: Sendable {
    case h264
    case hevc
}

/// Output quality preset — controls the bits-per-pixel target fed to the encoder.
public enum VideoQuality: String, Sendable, CaseIterable {
    case economy  = "economy"
    case balanced = "balanced"
    case high     = "high"

    /// Bits per pixel used to derive the target average bitrate.
    public var bitsPerPixel: Double {
        switch self {
        case .economy:  return 0.05
        case .balanced: return 0.10
        case .high:     return 0.18
        }
    }
}

/// How to size the output relative to the captured display.
public enum ResolutionPolicy: Sendable, Equatable {
    /// Native pixel dimensions of the display.
    case native
    /// Scale native dimensions by a factor (0 < factor <= 1).
    case scale(Double)
    /// Explicit output dimensions in pixels.
    case fixed(width: Int, height: Int)
}

/// Everything needed to start one recording. Pure value type.
public struct RecordingConfig: Sendable {
    public var source: CaptureSource
    public var fps: Int
    public var codec: VideoCodec
    public var quality: VideoQuality
    public var resolution: ResolutionPolicy
    public var showsCursor: Bool
    public var outputDirectory: URL

    // P2: optional circular camera bubble burned into the frame.
    /// `nil` = no camera overlay.
    public var camera: DeviceInfo?
    public var cameraBubble: BubbleLayout

    // P3: audio. Mic and system audio are written as independent tracks.
    /// `nil` = no microphone track.
    public var microphone: DeviceInfo?
    /// Capture system/desktop audio via ScreenCaptureKit.
    public var captureSystemAudio: Bool

    public init(
        source: CaptureSource = .mainDisplay,
        fps: Int = 30,
        codec: VideoCodec = .h264,
        quality: VideoQuality = .balanced,
        resolution: ResolutionPolicy = .native,
        showsCursor: Bool = true,
        outputDirectory: URL = FileManager.default.temporaryDirectory,
        camera: DeviceInfo? = nil,
        cameraBubble: BubbleLayout = BubbleLayout(),
        microphone: DeviceInfo? = nil,
        captureSystemAudio: Bool = false
    ) {
        self.source = source
        self.fps = fps
        self.codec = codec
        self.quality = quality
        self.resolution = resolution
        self.showsCursor = showsCursor
        self.outputDirectory = outputDirectory
        self.camera = camera
        self.cameraBubble = cameraBubble
        self.microphone = microphone
        self.captureSystemAudio = captureSystemAudio
    }

    /// Builds a timestamped output URL like `VideoLoom-20260621-143000.mp4`.
    public func makeOutputURL(now: Date = Date()) -> URL {
        let name = "VideoLoom-\(Self.outputFilenameFormatter.string(from: now)).mp4"
        return outputDirectory.appendingPathComponent(name)
    }

    private static let outputFilenameFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f
    }()
}
