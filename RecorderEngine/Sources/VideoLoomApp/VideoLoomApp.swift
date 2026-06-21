import SwiftUI

/// Menu-bar-only recorder. `LSUIElement` in the bundle's Info.plist keeps it out
/// of the Dock; the UI lives entirely in the menu-bar extra plus a settings
/// window.
@main
struct VideoLoomApp: App {
    @StateObject private var model = RecorderViewModel()

    var body: some Scene {
        MenuBarExtra {
            ControlPanelView(model: model)
        } label: {
            // Filled dot while recording, hollow otherwise.
            Image(systemName: model.isRecording
                ? "record.circle.fill"
                : "record.circle")
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(model: model)
        }
    }
}
