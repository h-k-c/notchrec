import Foundation

/// Events emitted by the engine. App and plugin both subscribe to `events()`.
public enum RecorderEvent: Sendable {
    case stateChanged(RecorderState)
    case durationUpdated(TimeInterval)
    case finished(URL)
    case failed(String)
}
