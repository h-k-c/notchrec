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
    /// Setup bar collapsed to a small orb to get out of the way. Expands on tap.
    @State private var collapsed = false

    var body: some View {
        VStack(spacing: 8) {
            if model.errorMessage != nil {
                PillBanner(model: model)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            Group {
                if model.justFinished {
                    FinishedBar(model: model)
                } else if model.isRecording {
                    RecordingBar(model: model)
                } else {
                    SetupBar(model: model, collapsed: $collapsed)
                }
            }
            .animation(Theme.morph, value: model.isRecording)
            .animation(Theme.morph, value: model.justFinished)
        }
        .animation(Theme.morph, value: model.errorMessage)
        .task { await model.refreshSources() }
    }
}

/// A compact banner above the pill for errors and missing-permission prompts.
/// Red for plain errors; when a privilege is missing it turns it into a call to
/// action with a button straight to System Settings.
private struct PillBanner: View {
    @ObservedObject var model: RecorderViewModel

    var body: some View {
        let isPermission = model.permissionMissing != nil
        HStack(spacing: 8) {
            Image(systemName: isPermission ? "lock.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isPermission ? Theme.orange : Theme.red)
            Text(model.errorMessage ?? "")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            if isPermission {
                Button(L.openSettings) { model.openPermissionSettings() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).frame(height: 24)
                    .background(Capsule().fill(Theme.blue))
            }
            Button { model.dismissError() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.inkDim)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: 360)
        .frame(height: 40)
        .pillGlass()
    }
}
