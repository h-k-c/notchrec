import Foundation

/// A capture device (camera or microphone), surfaced to UI for selection.
/// Pure value type — no AVFoundation type leaks into the public API.
public struct DeviceInfo: Sendable, Equatable, Identifiable, Hashable {
    public enum Kind: Sendable, Equatable, Hashable {
        case camera
        case microphone
    }

    /// `AVCaptureDevice.uniqueID` — stable across launches, used to re-resolve
    /// the underlying device at capture time.
    public let id: String
    /// `localizedName`, shown in pickers.
    public let name: String
    public let kind: Kind
    /// True for iPhone/iPad surfaced via Continuity Camera / Continuity device.
    public let isContinuity: Bool

    public init(id: String, name: String, kind: Kind, isContinuity: Bool) {
        self.id = id
        self.name = name
        self.kind = kind
        self.isContinuity = isContinuity
    }
}
