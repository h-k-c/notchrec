import SwiftUI

/// Menu-bar-only recorder. `LSUIElement` in the bundle's Info.plist keeps it out
/// of the Dock. The status item and the floating control panel are managed by
/// `AppDelegate` (AppKit) — not a SwiftUI `MenuBarExtra` — so the control surface
/// can be a fixed-size floating window instead of an auto-resizing popover.
@main
struct VideoLoomApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            SettingsView(model: appDelegate.model)
        }
    }
}
