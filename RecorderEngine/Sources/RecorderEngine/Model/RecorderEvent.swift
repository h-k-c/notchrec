import Foundation

/// Events emitted by the engine. App and plugin both subscribe to `events()`.
public enum RecorderEvent: Sendable {
    case stateChanged(RecorderState)
    case durationUpdated(TimeInterval)
    case finished(URL)
    case failed(String)
    /// Free space on the output volume dropped below the warning threshold while
    /// recording. Carries the remaining bytes. Below the critical floor the engine
    /// also auto-stops (a normal `.finished` follows).
    case lowDiskSpace(bytesFree: Int64)
}
