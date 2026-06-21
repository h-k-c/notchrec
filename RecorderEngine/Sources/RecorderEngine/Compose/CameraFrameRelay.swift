import CoreVideo
import Foundation

/// Thread-safe handoff of the most recent camera frame between queues: the
/// camera delivery queue writes, the screen/composite queue reads. Only the
/// latest frame is kept — we always composite against the freshest camera
/// image and drop anything older.
final class CameraFrameRelay: @unchecked Sendable {
    private let lock = NSLock()
    private var latest: CVPixelBuffer?

    func update(_ buffer: CVPixelBuffer) {
        lock.lock()
        latest = buffer
        lock.unlock()
    }

    /// Most recent camera frame, or `nil` if none yet (or cleared). When `nil`,
    /// the compositor passes the screen through unchanged.
    func current() -> CVPixelBuffer? {
        lock.lock()
        defer { lock.unlock() }
        return latest
    }

    /// Drop the held frame — used when the camera disconnects so compositing
    /// degrades gracefully to screen-only instead of freezing on a stale frame.
    func clear() {
        lock.lock()
        latest = nil
        lock.unlock()
    }
}
