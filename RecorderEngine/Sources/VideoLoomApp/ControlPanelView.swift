import AppKit
import RecorderEngine
import SwiftUI

/// The menu-bar popover. Entirely tile/chip based over frosted glass — no
/// dropdowns, no switches, no title chrome.
struct ControlPanelView: View {
    @ObservedObject var model: RecorderViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            captureModeTiles
            sourceTarget
            captureToggleTiles
            deviceChips

            recordButton
            statusRow
            footer
        }
        .padding(Theme.inset)
        .frame(width: Theme.panelWidth)
        .task { await model.refreshSources() }
    }

    // MARK: - Capture mode (Screen / Window / App)

    private var captureModeTiles: some View {
        HStack(spacing: 8) {
            ForEach(SourceKind.allCases) { kind in
                GlassTile(
                    icon: icon(for: kind),
                    title: kind.label,
                    isActive: model.sourceKind == kind,
                    disabled: model.isRecording
                ) {
                    model.sourceKind = kind
                }
            }
        }
    }

    private func icon(for kind: SourceKind) -> String {
        switch kind {
        case .display: return "display"
        case .window: return "macwindow"
        case .application: return "square.grid.2x2"
        }
    }

    // MARK: - Source target (which display / window / app)

    @ViewBuilder
    private var sourceTarget: some View {
        switch model.sourceKind {
        case .display:
            if model.displays.count > 1 {
                VStack(spacing: 8) {
                    ForEach(model.displays) { display in
                        GlassChip(
                            title: "\(display.name) · \(display.width)×\(display.height)",
                            isSelected: model.selectedDisplayID == display.id,
                            disabled: model.isRecording
                        ) {
                            model.selectedDisplayID = display.id
                        }
                    }
                }
            }
        case .window:
            ChipGrid(
                items: model.windows,
                title: windowLabel,
                isSelected: { model.selectedWindowID == $0.id },
                select: { model.selectedWindowID = $0.id },
                disabled: model.isRecording
            )
        case .application:
            ChipGrid(
                items: model.applications,
                title: { "\($0.name) (\($0.windowCount))" },
                isSelected: { model.selectedAppBundleID == $0.id },
                select: { model.selectedAppBundleID = $0.id },
                disabled: model.isRecording
            )
        }
    }

    private func windowLabel(_ window: WindowInfo) -> String {
        let title = window.title.isEmpty ? "Untitled" : window.title
        return window.appName.isEmpty ? title : "\(window.appName) · \(title)"
    }

    // MARK: - Capture toggles (Camera / Microphone / System audio)

    private var captureToggleTiles: some View {
        HStack(spacing: 8) {
            GlassTile(
                icon: "web.camera",
                title: "Camera",
                isActive: model.cameraEnabled,
                disabled: model.isRecording || model.cameras.isEmpty
            ) {
                model.cameraEnabled.toggle()
            }
            GlassTile(
                icon: "mic",
                title: "Mic",
                isActive: model.micEnabled,
                disabled: model.isRecording || model.microphones.isEmpty
            ) {
                model.micEnabled.toggle()
            }
            GlassTile(
                icon: "speaker.wave.2",
                title: "System",
                isActive: model.systemAudioEnabled,
                disabled: model.isRecording
            ) {
                model.systemAudioEnabled.toggle()
            }
        }
    }

    /// Device choosers shown only when their capture is on.
    @ViewBuilder
    private var deviceChips: some View {
        if model.cameraEnabled, model.cameras.count > 1 {
            chipColumn(model.cameras, selection: model.selectedCameraID) {
                model.selectedCameraID = $0
            }
        }
        if model.micEnabled, model.microphones.count > 1 {
            chipColumn(model.microphones, selection: model.selectedMicID) {
                model.selectedMicID = $0
            }
        }
    }

    private func chipColumn(
        _ devices: [DeviceInfo],
        selection: String?,
        select: @escaping (String) -> Void
    ) -> some View {
        VStack(spacing: 8) {
            ForEach(devices) { device in
                GlassChip(
                    title: device.name,
                    isSelected: selection == device.id,
                    disabled: model.isRecording
                ) {
                    select(device.id)
                }
            }
        }
    }

    // MARK: - Record button & status

    private var recordButton: some View {
        Button(action: model.toggleRecording) {
            HStack(spacing: 8) {
                Image(systemName: model.isRecording ? "stop.fill" : "record.circle.fill")
                Text(recordButtonTitle).fontWeight(.semibold)
                if model.isRecording {
                    Text(formattedElapsed)
                        .font(.system(.body, design: .monospaced))
                        .opacity(0.9)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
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
        case .recording: return "Stop"
        default: return "Start Recording"
        }
    }

    private var isRecordButtonBusy: Bool {
        if case .preparing = model.state { return true }
        if case .stopping = model.state { return true }
        return false
    }

    private var formattedElapsed: String {
        let total = Int(model.elapsed)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    @ViewBuilder
    private var statusRow: some View {
        if let error = model.errorMessage {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else if !model.isRecording, let output = model.lastOutput {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text(output.lastPathComponent)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("Reveal") {
                    NSWorkspace.shared.activateFileViewerSelecting([output])
                }
                .buttonStyle(.link)
                .font(.caption)
            }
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
    }
}
