import Foundation
import RecorderEngine

/// Display mode for the recording UI.
enum IslandDisplayMode: String, Equatable, Hashable {
    /// Self-rendered dynamic island in the screen notch area.
    case notch
    /// Original pill-shaped floating panel at the bottom.
    case pill
}

/// Which screen to show the dynamic island on when in notch mode.
enum IslandScreenTarget: String, Equatable, Hashable {
    /// Built-in display (e.g. MacBook internal screen with physical notch).
    case builtin
    /// First available external display.
    case external
}

/// How the camera overlay is rendered on screen during recording.
enum CameraStyle: String, Equatable {
    /// Circular floating bubble (Loom-style).
    case bubble
    /// Floating rounded camera window: the video clipped by big rounded
    /// corners, ringed with a thin glowing white edge and a soft drop shadow
    /// (the classic talking-head look) — no glass background. The 4:3 window
    /// over the 16:9 feed trims a little off each side. Raw value stays
    /// "rect" for backward compatibility with saved settings.
    case rect
    /// Person cut out from the camera background via Vision segmentation,
    /// shown with no frame — like macOS Presenter Overlay's large mode.
    case cutout
}

/// Low-frequency recording preferences, persisted in `UserDefaults`. The
/// control panel reads these when assembling a `RecordingConfig`; the settings
/// window edits them.
struct RecorderSettings: Equatable {
    var fps: Int
    var codecIsHEVC: Bool
    var quality: VideoQuality
    /// Output scale relative to native (1.0 = native resolution).
    var scale: Double
    var outputDirectory: URL
    var bubbleCorner: BubbleLayout.Corner
    var bubbleDiameterRatio: Double
    var bubbleMarginRatio: Double
    var cameraStyle: CameraStyle
    /// Show a 3-2-1 countdown before recording starts.
    var countdownEnabled: Bool
    /// Also export a standalone .m4a audio file alongside the video.
    var exportAudioFile: Bool
    /// Display mode: notch (dynamic island) or pill (floating panel).
    var islandDisplayMode: IslandDisplayMode
    /// Which screen the notch appears on (only applies when mode is `.notch`).
    var islandScreenTarget: IslandScreenTarget

    // MARK: Derived engine types

    var codec: VideoCodec { codecIsHEVC ? .hevc : .h264 }

    var resolution: ResolutionPolicy {
        scale >= 0.999 ? .native : .scale(scale)
    }

    var bubbleLayout: BubbleLayout {
        BubbleLayout(
            corner: bubbleCorner,
            diameterRatio: bubbleDiameterRatio,
            marginRatio: bubbleMarginRatio
        )
    }

    // MARK: Defaults

    static var defaultOutputDirectory: URL {
        FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
    }

    static let `default` = RecorderSettings(
        fps: 30,
        codecIsHEVC: false,
        quality: .balanced,
        scale: 1.0,
        outputDirectory: defaultOutputDirectory,
        bubbleCorner: .bottomRight,
        bubbleDiameterRatio: 0.18,
        bubbleMarginRatio: 0.03,
        cameraStyle: .bubble,
        countdownEnabled: true,
        exportAudioFile: false,
        islandDisplayMode: .notch,
        islandScreenTarget: .builtin
    )

    // MARK: Persistence

    private enum Key {
        static let fps = "fps"
        static let codecIsHEVC = "codecIsHEVC"
        static let quality = "quality"
        static let scale = "scale"
        static let outputDirectory = "outputDirectoryPath"
        static let bubbleCorner = "bubbleCorner"
        static let bubbleDiameterRatio = "bubbleDiameterRatio"
        static let bubbleMarginRatio = "bubbleMarginRatio"
        static let cameraStyle = "cameraStyle"
        static let countdownEnabled = "countdownEnabled"
        static let exportAudioFile = "exportAudioFile"
        static let islandDisplayMode = "islandDisplayMode"
        static let islandScreenTarget = "islandScreenTarget"
    }

    static func load(from defaults: UserDefaults = .standard) -> RecorderSettings {
        var settings = RecorderSettings.default
        if defaults.object(forKey: Key.fps) != nil {
            settings.fps = max(1, defaults.integer(forKey: Key.fps))
        }
        if defaults.object(forKey: Key.codecIsHEVC) != nil {
            settings.codecIsHEVC = defaults.bool(forKey: Key.codecIsHEVC)
        }
        if let raw = defaults.string(forKey: Key.quality),
           let q = VideoQuality(rawValue: raw) {
            settings.quality = q
        }
        if defaults.object(forKey: Key.scale) != nil {
            settings.scale = min(max(defaults.double(forKey: Key.scale), 0.1), 1.0)
        }
        if let path = defaults.string(forKey: Key.outputDirectory) {
            settings.outputDirectory = URL(fileURLWithPath: path, isDirectory: true)
        }
        if let raw = defaults.string(forKey: Key.bubbleCorner),
           let corner = BubbleLayout.Corner(rawValue: raw) {
            settings.bubbleCorner = corner
        }
        if defaults.object(forKey: Key.bubbleDiameterRatio) != nil {
            settings.bubbleDiameterRatio = defaults.double(forKey: Key.bubbleDiameterRatio)
        }
        if defaults.object(forKey: Key.bubbleMarginRatio) != nil {
            settings.bubbleMarginRatio = defaults.double(forKey: Key.bubbleMarginRatio)
        }
        if let raw = defaults.string(forKey: Key.cameraStyle),
           let style = CameraStyle(rawValue: raw) {
            settings.cameraStyle = style
        }
        if defaults.object(forKey: Key.countdownEnabled) != nil {
            settings.countdownEnabled = defaults.bool(forKey: Key.countdownEnabled)
        }
        if defaults.object(forKey: Key.exportAudioFile) != nil {
            settings.exportAudioFile = defaults.bool(forKey: Key.exportAudioFile)
        }
        if let raw = defaults.string(forKey: Key.islandDisplayMode),
           let mode = IslandDisplayMode(rawValue: raw) {
            settings.islandDisplayMode = mode
        }
        if let raw = defaults.string(forKey: Key.islandScreenTarget),
           let target = IslandScreenTarget(rawValue: raw) {
            settings.islandScreenTarget = target
        }
        return settings
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(fps, forKey: Key.fps)
        defaults.set(codecIsHEVC, forKey: Key.codecIsHEVC)
        defaults.set(quality.rawValue, forKey: Key.quality)
        defaults.set(scale, forKey: Key.scale)
        defaults.set(outputDirectory.path, forKey: Key.outputDirectory)
        defaults.set(bubbleCorner.rawValue, forKey: Key.bubbleCorner)
        defaults.set(bubbleDiameterRatio, forKey: Key.bubbleDiameterRatio)
        defaults.set(bubbleMarginRatio, forKey: Key.bubbleMarginRatio)
        defaults.set(cameraStyle.rawValue, forKey: Key.cameraStyle)
        defaults.set(countdownEnabled, forKey: Key.countdownEnabled)
        defaults.set(exportAudioFile, forKey: Key.exportAudioFile)
        defaults.set(islandDisplayMode.rawValue, forKey: Key.islandDisplayMode)
        defaults.set(islandScreenTarget.rawValue, forKey: Key.islandScreenTarget)
    }
}
