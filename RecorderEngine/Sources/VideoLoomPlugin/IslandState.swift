// VideoLoom Plugin — island state model
import Foundation

struct IslandState {
    var state: String = "idle"      // "idle" | "recording" | "paused" | "finished"
    var startedAt: Double?
    var micEnabled: Bool = false
    var cameraEnabled: Bool = false
    var annotating: Bool = false
    var sourceKind: String = "display"
    var fileName: String?
    var fileURL: String?
    var shotToken: Int = 0
    var shotPath: String?
}
