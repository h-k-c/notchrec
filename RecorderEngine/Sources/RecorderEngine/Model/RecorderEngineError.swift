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
        case .alreadyRecording:             return "已在录制中"
        case .notRecording:                 return "当前未在录制"
        case .permissionDenied:             return "缺少屏幕录制权限"
        case .sourceUnavailable(let s):     return "采集源不可用：\(s)"
        case .writerFailed(let e):          return "写入失败：\(e.localizedDescription)"
        case .captureFailed(let e):         return "采集失败：\(e.localizedDescription)"
        }
    }
}
