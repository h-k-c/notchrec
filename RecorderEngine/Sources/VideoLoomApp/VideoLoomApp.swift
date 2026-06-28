import AppKit
import SwiftUI

@main
struct VideoLoomApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // Keep the SwiftUI Settings scene as fallback, but openSettings() now
        // uses a manually-managed AppKit window for reliability on macOS 14/15.
        Settings {
            SettingsView(model: appDelegate.model)
        }
    }
}
