import AppKit
import Combine
import RecorderEngine
import SwiftUI

/// Owns the floating island (orb + attached control panel as one morphing
/// window). VideoLoom's only on-screen presence is the island — no menu-bar
/// item. Launching shows the orb; clicking expands the control panel from it;
/// dragging moves it. The island collapses to the orb while recording so the
/// panel isn't captured (the orb turns red and stays so you can stop).
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    let model = RecorderViewModel()

    private lazy var island = IslandWindow(model: model)
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        island.contextMenu = makeContextMenu()
        island.onStopRequested = { [weak self] in self?.model.toggleRecording() }
        island.show()

        model.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.island.setRecording(Self.isRecording(state))
            }
            .store(in: &cancellables)
    }

    // MARK: - Context menu

    private func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "Settings…", action: #selector(showSettingsItem), keyEquivalent: ",")
            .target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit VideoLoom", action: #selector(quit), keyEquivalent: "q")
            .target = self
        return menu
    }

    @objc private func showSettingsItem() {
        openSettings()
    }

    @objc private func quit() {
        NSApplication.shared.terminate(nil)
    }

    private static func isRecording(_ state: RecorderState) -> Bool {
        switch state {
        case .recording, .preparing, .stopping: return true
        default: return false
        }
    }
}
