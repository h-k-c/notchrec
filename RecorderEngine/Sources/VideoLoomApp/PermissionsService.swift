import AVFoundation
import AppKit
import ScreenCaptureKit

@MainActor
enum PermissionsService {

    enum Kind { case screen, camera, microphone }

    /// Check camera and microphone permissions only.
    /// Screen recording permission is NOT pre-checked here — SCK on macOS 15
    /// returns -3801 even when System Settings shows permission as granted for
    /// ad-hoc signed apps. Instead, we let the recording engine attempt capture
    /// and surface a permission error only if it actually fails.
    static func ensure(camera: Bool, microphone: Bool) async -> Kind? {
        if camera, await !requestMedia(.video) { return .camera }
        if microphone, await !requestMedia(.audio) { return .microphone }
        return nil
    }

    /// Returns true if the SCK error looks like a permission denial.
    static func isScreenPermissionError(_ error: Error) -> Bool {
        let e = error as NSError
        return e.code == -3801 && e.domain.contains("ScreenCaptureKit")
    }

    static func mediaGranted(_ type: AVMediaType) -> Bool {
        AVCaptureDevice.authorizationStatus(for: type) == .authorized
    }

    static func label(_ kind: Kind) -> String {
        switch kind {
        case .screen: return "屏幕录制"
        case .camera: return "摄像头"
        case .microphone: return "麦克风"
        }
    }

    static func openSettings(for kind: Kind) {
        let anchor: String
        switch kind {
        case .screen: anchor = "Privacy_ScreenRecording"
        case .camera: anchor = "Privacy_Camera"
        case .microphone: anchor = "Privacy_Microphone"
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
            NSWorkspace.shared.open(url)
        }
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
}
