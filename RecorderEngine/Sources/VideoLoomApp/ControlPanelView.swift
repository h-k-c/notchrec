import AppKit
import RecorderEngine
import SwiftUI

/// The menu-bar popover: pick a source, toggle camera/audio, start/stop.
struct ControlPanelView: View {
    @ObservedObject var model: RecorderViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            Divider()

            sourceSection
            captureToggles

            Divider()

            recordButton

            if model.isRecording {
                recordingStatus
            } else if let output = model.lastOutput {
                lastOutputRow(output)
            }

            if let error = model.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()
            footer
        }
        .padding(16)
        .frame(width: 320)
        .task { await model.refreshSources() }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Image(systemName: "record.circle")
                .foregroundStyle(.red)
            Text("VideoLoom")
                .font(.headline)
            Spacer()
        }
    }

    // MARK: - Source selection

    private var sourceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Capture", selection: $model.sourceKind) {
                ForEach(SourceKind.allCases) { kind in
                    Text(kind.label).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(model.isRecording)

            switch model.sourceKind {
            case .display:
                Text("Records the main display.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .window:
                windowPicker
            case .application:
                applicationPicker
            }
        }
    }

    private var windowPicker: some View {
        Picker("Window", selection: $model.selectedWindowID) {
            ForEach(model.windows) { window in
                Text(windowLabel(window)).tag(Optional(window.id))
            }
        }
        .labelsHidden()
        .disabled(model.isRecording || model.windows.isEmpty)
    }

    private var applicationPicker: some View {
        Picker("Application", selection: $model.selectedAppBundleID) {
            ForEach(model.applications) { app in
                Text("\(app.name) (\(app.windowCount))").tag(Optional(app.id))
            }
        }
        .labelsHidden()
        .disabled(model.isRecording || model.applications.isEmpty)
    }

    private func windowLabel(_ window: WindowInfo) -> String {
        let title = window.title.isEmpty ? "Untitled" : window.title
        return window.appName.isEmpty ? title : "\(window.appName): \(title)"
    }

    // MARK: - Capture toggles

    private var captureToggles: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $model.cameraEnabled) {
                Label("Camera bubble", systemImage: "web.camera")
            }
            .disabled(model.isRecording || model.cameras.isEmpty)

            if model.cameraEnabled, !model.cameras.isEmpty {
                devicePicker(devices: model.cameras, selection: $model.selectedCameraID)
            }

            Toggle(isOn: $model.micEnabled) {
                Label("Microphone", systemImage: "mic")
            }
            .disabled(model.isRecording || model.microphones.isEmpty)

            if model.micEnabled, !model.microphones.isEmpty {
                devicePicker(devices: model.microphones, selection: $model.selectedMicID)
            }

            Toggle(isOn: $model.systemAudioEnabled) {
                Label("System audio", systemImage: "speaker.wave.2")
            }
            .disabled(model.isRecording)
        }
    }

    private func devicePicker(devices: [DeviceInfo], selection: Binding<String?>) -> some View {
        Picker("", selection: selection) {
            ForEach(devices) { device in
                Text(device.name).tag(Optional(device.id))
            }
        }
        .labelsHidden()
        .padding(.leading, 24)
    }

    // MARK: - Record button & status

    private var recordButton: some View {
        Button(action: model.toggleRecording) {
            HStack {
                Image(systemName: model.isRecording ? "stop.fill" : "record.circle.fill")
                Text(recordButtonTitle)
                    .fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
        }
        .controlSize(.large)
        .buttonStyle(.borderedProminent)
        .tint(model.isRecording ? .gray : .red)
        .disabled(isRecordButtonDisabled)
    }

    private var recordButtonTitle: String {
        switch model.state {
        case .preparing: return "Starting…"
        case .stopping: return "Stopping…"
        case .recording: return "Stop Recording"
        default: return "Start Recording"
        }
    }

    private var isRecordButtonDisabled: Bool {
        if case .preparing = model.state { return true }
        if case .stopping = model.state { return true }
        return false
    }

    private var recordingStatus: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(.red)
                .frame(width: 8, height: 8)
            Text(formattedElapsed)
                .font(.system(.body, design: .monospaced))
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

    // MARK: - Footer

    private var footer: some View {
        HStack {
            SettingsLink {
                Label("Settings", systemImage: "gearshape")
            }
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
        .font(.callout)
    }
}
