import AppKit
import RecorderEngine
import SwiftUI

/// Low-frequency preferences. Edits `model.settings` and persists on change.
struct SettingsView: View {
    @ObservedObject var model: RecorderViewModel

    var body: some View {
        Form {
            Section("Output") {
                LabeledContent("Folder") {
                    HStack {
                        Text(model.settings.outputDirectory.path)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                        Button("Choose…", action: chooseFolder)
                    }
                }
            }

            Section("Video") {
                Picker("Codec", selection: $model.settings.codecIsHEVC) {
                    Text("H.264").tag(false)
                    Text("HEVC").tag(true)
                }

                Stepper(value: $model.settings.fps, in: 10...60, step: 5) {
                    LabeledContent("Frame rate", value: "\(model.settings.fps) fps")
                }

                Picker("Resolution", selection: $model.settings.scale) {
                    Text("Native").tag(1.0)
                    Text("75%").tag(0.75)
                    Text("50%").tag(0.5)
                }
            }

            Section("Camera bubble") {
                Picker("Corner", selection: $model.settings.bubbleCorner) {
                    ForEach(BubbleLayout.Corner.allCases, id: \.self) { corner in
                        Text(cornerLabel(corner)).tag(corner)
                    }
                }

                Slider(
                    value: $model.settings.bubbleDiameterRatio,
                    in: 0.10...0.30
                ) {
                    Text("Size")
                } minimumValueLabel: {
                    Text("S").font(.caption)
                } maximumValueLabel: {
                    Text("L").font(.caption)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 380)
        .onChange(of: model.settings) { _, newValue in
            newValue.save()
        }
    }

    private func cornerLabel(_ corner: BubbleLayout.Corner) -> String {
        switch corner {
        case .topLeft: return "Top Left"
        case .topRight: return "Top Right"
        case .bottomLeft: return "Bottom Left"
        case .bottomRight: return "Bottom Right"
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = model.settings.outputDirectory
        if panel.runModal() == .OK, let url = panel.url {
            model.settings.outputDirectory = url
        }
    }
}
