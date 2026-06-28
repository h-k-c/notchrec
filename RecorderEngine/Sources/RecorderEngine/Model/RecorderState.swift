import Foundation

/// Lifecycle of the recorder. Pure value type — no UI dependency.
public enum RecorderState: Sendable, Equatable {
    case idle
    case preparing
    case recording
    case stopping
    case error(String)

    public var isActive: Bool {
        switch self {
        case .recording, .preparing, .stopping: return true
        default: return false
        }
    }
}
