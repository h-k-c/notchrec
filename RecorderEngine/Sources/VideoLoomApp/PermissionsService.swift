import AVFoundation
import AppKit
import CoreGraphics

/// TCC permission checks + prompts for the three capture privileges, plus
/// shortcuts to the right System Settings pane when the user has denied one.
/// Screen Recording is mandatory; Camera/Microphone only matter when those
/// sources are enabled.
@MainActor
enum PermissionsService {

    enum Kind { case screen, camera, microphone }

    /// Screen Recording is granted (CoreGraphics preflight — no prompt).
    static var screenGranted: Bool { CGPreflightScreenCaptureAccess() }

    static func mediaGranted(_ type: AVMediaType) -> Bool {
        AVCaptureDevice.authorizationStatus(for: type) == .authorized
    }

    /// Ensure every privilege the requested recording needs is granted, prompting
    /// where the status is still undetermined. Returns the first missing kind, or
    /// `nil` when everything is good to go.
    static func ensure(camera: Bool, microphone: Bool) async -> Kind? {
        if !screenGranted {
            // Triggers the system prompt the first time; the grant only takes
            // effect on next launch, so the caller surfaces guidance regardless.
            _ = CGRequestScreenCaptureAccess()
            if !screenGranted { return .screen }
        }
        if camera, await !requestMedia(.video) { return .camera }
        if microphone, await !requestMedia(.audio) { return .microphone }
        return nil
    }

    private static func requestMedia(_ type: AVMediaType) async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: type) {
        case .authorized: return true
        case .notDetermined:
            return await withCheckedContinuation { cont in
                AVCaptureDevice.requestAccess(for: type) { cont.resume(returning: $0) }
            }
        default: return false
        }
    }

    /// Human label for an error message.
    static func label(_ kind: Kind) -> String {
        switch kind {
        case .screen: return "屏幕录制"
        case .camera: return "摄像头"
        case .microphone: return "麦克风"
        }
    }

    /// Open the matching System Settings → Privacy pane.
    static func openSettings(for kind: Kind) {
        let anchor: String
        switch kind {
        case .screen: anchor = "Privacy_ScreenCapture"
        case .camera: anchor = "Privacy_Camera"
        case .microphone: anchor = "Privacy_Microphone"
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
            NSWorkspace.shared.open(url)
        }
    }
}
