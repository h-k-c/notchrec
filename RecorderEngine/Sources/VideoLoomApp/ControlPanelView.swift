import AppKit
import RecorderEngine
import SwiftUI

/// The menu-bar popover: pick a source, toggle camera/audio, start/stop.
/// Loom-inspired layout — capture-mode tiles, grouped device rows, a prominent
/// record button.
struct ControlPanelView: View {
    @ObservedObject var model: RecorderViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            header
            captureModeTiles
            sourceDetail
            devicesCard

            recordButton

            if model.isRecording {
                recordingStatus
            } else if let output = model.lastOutput {
                lastOutputRow(output)
            }

            if let error = model.errorMessage {
                errorRow(error)
            }

            footer
        }
        .padding(Theme.inset)
        .frame(width: Theme.panelWidth)
        .task { await model.refreshSources() }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "record.circle.fill")
                .foregroundStyle(.red)
                .font(.title3)
            Text("VideoLoom")
                .font(.headline)
            Spacer()
            if model.isRecording {
                recordingPill
            }
        }
    }

    private var recordingPill: some View {
        HStack(spacing: 5) {
            Circle().fill(.red).frame(width: 7, height: 7)
            Text(formattedElapsed)
                .font(.system(.caption, design: .monospaced))
                .fontWeight(.medium)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.red.opacity(0.12)))
    }

    // MARK: - Capture mode

    private var captureModeTiles: some View {
        HStack(spacing: 8) {
            ForEach(SourceKind.allCases) { kind in
                CaptureModeTile(
                    icon: icon(for: kind),
                    title: kind.label,
                    isSelected: model.sourceKind == kind
                ) {
                    model.sourceKind = kind
                }
            }
        }
        .disabled(model.isRecording)
        .opacity(model.isRecording ? 0.5 : 1)
    }

    private func icon(for kind: SourceKind) -> String {
        switch kind {
        case .display: return "display"
        case .window: return "macwindow"
        case .application: return "square.grid.2x2"
        }
    }

    // MARK: - Source detail (contextual picker under the tiles)

    @ViewBuilder
    private var sourceDetail: some View {
        switch model.sourceKind {
        case .display:
            if model.displays.count > 1 {
                detailPicker("Display", selection: $model.selectedDisplayID) {
                    ForEach(model.displays) { display in
                        Text("\(display.name) · \(display.width)×\(display.height)")
                            .tag(Optional(display.id))
                    }
                }
            }
        case .window:
            detailPicker("Window", selection: $model.selectedWindowID) {
                ForEach(model.windows) { window in
                    Text(windowLabel(window)).tag(Optional(window.id))
                }
            }
            .disabled(model.windows.isEmpty)
        case .application:
            detailPicker("Application", selection: $model.selectedAppBundleID) {
                ForEach(model.applications) { app in
                    Text("\(app.name) (\(app.windowCount))").tag(Optional(app.id))
                }
            }
            .disabled(model.applications.isEmpty)
        }
    }

    private func detailPicker<T: Hashable, Content: View>(
        _ label: String,
        selection: Binding<T>,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Picker(label, selection: selection, content: content)
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .disabled(model.isRecording)
    }

    private func windowLabel(_ window: WindowInfo) -> String {
        let title = window.title.isEmpty ? "Untitled" : window.title
        return window.appName.isEmpty ? title : "\(window.appName): \(title)"
    }

    // MARK: - Devices

    private var devicesCard: some View {
        VStack(spacing: 10) {
            DeviceToggleRow(
                icon: "web.camera",
                title: "Camera bubble",
                isOn: $model.cameraEnabled,
                devices: model.cameras,
                selection: $model.selectedCameraID,
                disabled: model.isRecording || model.cameras.isEmpty
            )
            Divider()
            DeviceToggleRow(
                icon: "mic",
                title: "Microphone",
                isOn: $model.micEnabled,
                devices: model.microphones,
                selection: $model.selectedMicID,
                disabled: model.isRecording || model.microphones.isEmpty
            )
            Divider()
            Toggle(isOn: $model.systemAudioEnabled) {
                Label {
                    Text("System audio")
                } icon: {
                    Image(systemName: "speaker.wave.2")
                        .foregroundStyle(model.systemAudioEnabled ? Color.accentColor : .secondary)
                        .frame(width: 18)
                }
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(model.isRecording)
        }
        .card()
    }

    // MARK: - Record button & status

    private var recordButton: some View {
        Button(action: model.toggleRecording) {
            HStack(spacing: 8) {
                Image(systemName: model.isRecording ? "stop.fill" : "record.circle.fill")
                Text(recordButtonTitle).fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
        .controlSize(.large)
        .buttonStyle(.borderedProminent)
        .tint(model.isRecording ? .secondary : .red)
        .disabled(isRecordButtonBusy)
    }

    private var recordButtonTitle: String {
        switch model.state {
        case .preparing: return "Starting…"
        case .stopping: return "Stopping…"
        case .recording: return "Stop Recording"
        default: return "Start Recording"
        }
    }

    private var isRecordButtonBusy: Bool {
        if case .preparing = model.state { return true }
        if case .stopping = model.state { return true }
        return false
    }

    private var recordingStatus: some View {
        HStack(spacing: 6) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .foregroundStyle(.red)
            Text("Recording \(formattedElapsed)")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
        }
    }

    private var formattedElapsed: String {
        let total = Int(model.elapsed)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    private func lastOutputRow(_ url: URL) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            Text(url.lastPathComponent)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Button("Reveal") {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
            .buttonStyle(.link)
            .font(.caption)
        }
    }

    private func errorRow(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            SettingsLink {
                Label("Settings", systemImage: "gearshape")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            Spacer()
            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Label("Quit", systemImage: "power")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
        .font(.callout)
        .padding(.top, 2)
    }
}
