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
public final class DeviceCatalog: @unchecked Sendable {

    public struct Catalog: Sendable, Equatable {
        public var cameras: [DeviceInfo]
        public var microphones: [DeviceInfo]
    }

    public static let shared = DeviceCatalog()

    /// Current cameras. Default video device first (deduped by uniqueID).
    static func cameras() -> [DeviceInfo] {
        let session = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
            mediaType: .video,
            position: .unspecified
        )

        var ordered = session.devices
        if let defaultDevice = AVCaptureDevice.default(for: .video) {
            ordered.removeAll { $0.uniqueID == defaultDevice.uniqueID }
            ordered.insert(defaultDevice, at: 0)
        }

        var seen = Set<String>()
        return ordered.compactMap { device in
            guard seen.insert(device.uniqueID).inserted else { return nil }
            return DeviceInfo(
                id: device.uniqueID,
                name: device.localizedName,
                kind: .camera,
                isContinuity: device.deviceType == .continuityCamera
            )
        }
    }

    /// Current microphones (incl. iPhone via Continuity).
    static func microphones() -> [DeviceInfo] {
        let session = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone, .external],
            mediaType: .audio,
            position: .unspecified
        )

        var seen = Set<String>()
        return session.devices.compactMap { device in
            guard seen.insert(device.uniqueID).inserted else { return nil }
            // Continuity mics surface as `.external`; the model id reliably
            // marks an iPhone/iPad. Avoid over-claiming for regular USB mics.
            let looksLikeContinuity = device.deviceType == .external
                && (device.modelID.contains("iPhone") || device.modelID.contains("iPad"))
            return DeviceInfo(
                id: device.uniqueID,
                name: device.localizedName,
                kind: .microphone,
                isContinuity: looksLikeContinuity
            )
        }
    }

    // MARK: - Observation

    /// Internal observer set tracked per returned token, so a single
    /// `stopObserving` call tears down every observer this start created.
    private final class Subscription {
        let observers: [NSObjectProtocol]
        let workItemBox: WorkItemBox
        init(observers: [NSObjectProtocol], workItemBox: WorkItemBox) {
            self.observers = observers
            self.workItemBox = workItemBox
        }
    }

    /// Holds the pending debounce work item. Confined to the main queue (all
    /// reads/writes happen inside `DispatchQueue.main`), hence `@unchecked`.
    private final class WorkItemBox: @unchecked Sendable {
        var pending: DispatchWorkItem?
    }

    private let lock = NSLock()
    private var subscriptions: [ObjectIdentifier: Subscription] = [:]

    /// Observe hot-plug. Callback fires on main queue with the refreshed catalog,
    /// debounced/coalesced within ~300ms. Returns a token; pass it to `stopObserving`.
    @discardableResult
    public func startObserving(_ onChange: @escaping @Sendable (Catalog) -> Void) -> NSObjectProtocol {
        let box = WorkItemBox()

        // Coalesce bursts of connect/disconnect events into one rebuild.
        let schedule: @Sendable () -> Void = {
            DispatchQueue.main.async {
                box.pending?.cancel()
                let work = DispatchWorkItem {
                    let catalog = Catalog(
                        cameras: DeviceCatalog.cameras(),
                        microphones: DeviceCatalog.microphones()
                    )
                    onChange(catalog)
                }
                box.pending = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
            }
        }

        let center = NotificationCenter.default
        let connected = center.addObserver(
            forName: AVCaptureDevice.wasConnectedNotification,
            object: nil, queue: nil
        ) { _ in schedule() }
        let disconnected = center.addObserver(
            forName: AVCaptureDevice.wasDisconnectedNotification,
            object: nil, queue: nil
        ) { _ in schedule() }

        let subscription = Subscription(
            observers: [connected, disconnected],
            workItemBox: box
        )
        // The subscription instance doubles as the token: ObjectIdentifier keys
        // the internal registry, and it conforms to NSObjectProtocol via NSObject.
        let token = Token(subscription: subscription)
        lock.lock()
        subscriptions[ObjectIdentifier(token)] = subscription
        lock.unlock()
        return token
    }

    public func stopObserving(_ token: NSObjectProtocol) {
        lock.lock()
        let subscription = subscriptions.removeValue(forKey: ObjectIdentifier(token))
        lock.unlock()

        guard let subscription else { return }
        for observer in subscription.observers {
            NotificationCenter.default.removeObserver(observer)
        }
        DispatchQueue.main.async {
            subscription.workItemBox.pending?.cancel()
            subscription.workItemBox.pending = nil
        }
    }

    /// Opaque token returned to callers; retains its `Subscription` and keys the
    /// internal registry by identity.
    private final class Token: NSObject {
        let subscription: Subscription
        init(subscription: Subscription) { self.subscription = subscription }
    }
}
