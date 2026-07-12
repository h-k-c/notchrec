import CoreGraphics

struct SourceSelection: Equatable {
    var kind: SourceKind = .display
    var displayID: CGDirectDisplayID? = nil
    var windowID: CGWindowID? = nil
    var appBundleID: String? = nil
    var region: CGRect? = nil
    var regionDisplayID: CGDirectDisplayID? = nil
}

struct DeviceConfig: Equatable {
    var cameraEnabled: Bool = false
    var cameraID: String? = nil
    var micEnabled: Bool = false
    var micID: String? = nil
    var systemAudioEnabled: Bool = false
}
