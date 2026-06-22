import Foundation

/// Reads free space on the volume backing a recording's output, and defines the
/// thresholds the engine acts on. Stateless — the engine owns the polling loop.
enum DiskSpaceMonitor {

    /// Warn the user (emit `.lowDiskSpace`) once free space drops below this.
    static let warningThreshold: Int64 = 2_000_000_000   // 2 GB

    /// Auto-stop and finalize below this floor, before a failed write can corrupt
    /// the tail of the recording.
    static let criticalThreshold: Int64 = 500_000_000    // 500 MB

    /// Bytes available *for important usage* on the volume containing `url`
    /// (the OS may purge caches to satisfy this, so it's the realistic figure for
    /// "can I keep writing this file"). `nil` if it can't be determined.
    static func availableBytes(at url: URL) -> Int64? {
        let dir = url.hasDirectoryPath ? url : url.deletingLastPathComponent()
        let values = try? dir.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }
}
