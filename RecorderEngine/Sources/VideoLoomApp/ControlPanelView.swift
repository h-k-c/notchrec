import RecorderEngine
import SwiftUI

/// The floating control pill, a 1:1 reproduction of the designer's widget
/// (`videoloom-widget.html`). It has two faces sharing one glass capsule:
///
///  • **Setup** (`SetupBar`) — camera circle · screen/window/app modes ·
///    camera/mic/audio device pickers · gear · the record button.
///  • **Recording** (`RecordingBar`) — REC indicator · timer · mic meter ·
///    pause/mic/shot/annotate/minimize/stop, collapsing to a "saved"
///    (`FinishedBar`) bar when a recording finishes.
///
/// This type is just the shell: it picks the current face, runs the
/// face-switch animation, and owns the pill-wide drag gesture. The faces and
/// shared pieces live in `SetupBar.swift`, `RecordingBar.swift`,
/// `PillParts.swift` and `PillControls.swift`.
struct ControlPanelView: View {
    @ObservedObject var model: RecorderViewModel
    /// Called on each drag step (the window reads the live mouse position itself,
    /// so no translation is passed) and once on release. Supplied by
    /// `IslandWindow`; the pill owns the drag so a release is never mistaken for a
    /// tap (the bug where moving the pill re-expanded it).
    var onDrag: () -> Void = {}
    var onDragEnd: () -> Void = {}
    /// Setup bar collapsed to a small orb to get out of the way. Expands on tap.
    @State private var collapsed = false

    var body: some View {
        Group {
            if model.justFinished {
                FinishedBar(model: model)
            } else if model.isRecording {
                RecordingBar(model: model)
            } else {
                SetupBar(model: model, collapsed: $collapsed)
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: model.isRecording)
        .animation(.easeOut(duration: 0.2), value: model.justFinished)
        // Drag the whole pill to move its window. `minimumDistance: 6` means a
        // stationary press still reaches the buttons/orb as a tap — only real
        // movement starts a drag — so dragging never fires a click. Runs
        // simultaneously so embedded controls keep working.
        .simultaneousGesture(
            DragGesture(minimumDistance: 6)
                .onChanged { _ in onDrag() }
                .onEnded { _ in onDragEnd() }
        )
        .task { await model.refreshSources() }
    }
}
