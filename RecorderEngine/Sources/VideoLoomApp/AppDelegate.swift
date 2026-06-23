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
    private let hotKey = HotKeyCenter()
    private var cancellables = Set<AnyCancellable>()

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Block macOS from restoring windows saved in previous sessions.
        // As a menu-bar-only app the only window we ever show is the pill —
        // we manage its lifecycle ourselves, not via state restoration.
        UserDefaults.standard.set(true, forKey: "ApplePersistenceIgnoreState")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        island.show()

        // SwiftUI's Settings scene restores its window independently of the
        // macOS state-restoration system, so ApplePersistenceIgnoreState alone
        // isn't enough. Close every non-panel window after launch — the pill is
        // an NSPanel, so it's safe; everything else (Settings, etc.) goes away.
        DispatchQueue.main.async {
            for w in NSApp.windows where !(w is NSPanel) { w.close() }
        }

        NotificationService.requestAuthorization()

        // ⌘⇧R toggles recording from anywhere.
        hotKey.register { [weak self] in self?.model.toggleRecording() }

        model.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.island.setRecording(Self.isRecording(state))
            }
            .store(in: &cancellables)
    }

    private static func isRecording(_ state: RecorderState) -> Bool {
        switch state {
        case .recording, .preparing, .stopping: return true
        default: return false
        }
    }
}
