import AVFoundation
import Foundation

/// Enumerates capture devices and reports hot-plug changes. Maps AVFoundation
/// devices to the pure `DeviceInfo` value type — no AVFoundation types leak out.
///
/// Contract (do not change without updating the engine):
/// - `cameras()` / `microphones()` return the currently available devices as
///   `[DeviceInfo]`, default device first when determinable.
/// - `isContinuity` is true for iPhone/iPad surfaced via Continuity
///   (`deviceType == .continuityCamera`, or `.external` devices identified as
///   Continuity / a connected iPhone mic).
/// - `startObserving(_:)` begins watching for connect/disconnect and invokes
///   the callback (on the main queue) with the refreshed full catalog; returns
///   a token. `stopObserving(_:)` cancels it.
final class DeviceCatalog: @unchecked Sendable {

    struct Catalog: Sendable, Equatable {
        var cameras: [DeviceInfo]
        var microphones: [DeviceInfo]
    }

    static let shared = DeviceCatalog()

    /// Current cameras.
    static func cameras() -> [DeviceInfo] {
        // TODO(agent): AVCaptureDevice.DiscoverySession with deviceTypes
        // [.builtInWideAngleCamera, .external, .continuityCamera] for .video,
        // mapped to DeviceInfo(kind: .camera, isContinuity: type == .continuityCamera).
        []
    }

    /// Current microphones (incl. iPhone via Continuity).
    static func microphones() -> [DeviceInfo] {
        // TODO(agent): DiscoverySession for .audio (deviceTypes incl.
        // .microphone / .external), mapped to DeviceInfo(kind: .microphone).
        []
    }

    /// Observe hot-plug. Callback fires on main queue with the refreshed catalog.
    /// Returns a token; pass it to `stopObserving`.
    @discardableResult
    func startObserving(_ onChange: @escaping @Sendable (Catalog) -> Void) -> NSObjectProtocol {
        // TODO(agent): subscribe to AVCaptureDevice
        // .wasConnectedNotification / .wasDisconnectedNotification, debounce,
        // rebuild Catalog(cameras:microphones:), dispatch to main.
        // Placeholder token so the package compiles:
        NotificationCenter.default.addObserver(
            forName: .init("VideoLoom.DeviceCatalog.noop"),
            object: nil, queue: nil
        ) { _ in }
    }

    func stopObserving(_ token: NSObjectProtocol) {
        NotificationCenter.default.removeObserver(token)
    }
}
