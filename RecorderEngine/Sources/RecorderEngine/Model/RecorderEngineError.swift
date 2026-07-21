import Foundation

public enum RecorderEngineError: LocalizedError {
    case alreadyRecording
    case notRecording
    case permissionDenied
    case sourceUnavailable(String)
    case writerFailed(Error)
    case captureFailed(Error)

    public var errorDescription: String? {
        switch self {
        case .alreadyRecording:             return "Already recording"
        case .notRecording:                 return "Not currently recording"
        case .permissionDenied:             return "Screen recording permission required"
        case .sourceUnavailable(let s):     return "Capture source unavailable: \(s)"
        case .writerFailed(let e):          return "Write failed: \(e.localizedDescription)"
        case .captureFailed(let e):         return "Capture failed: \(e.localizedDescription)"
        }
    }
}
