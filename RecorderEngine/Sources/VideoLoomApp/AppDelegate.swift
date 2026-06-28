import AppKit
import Combine
import RecorderEngine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    static weak var shared: AppDelegate?

    let model = RecorderViewModel()
    private var settingsWindow: NSWindow?

    private lazy var island = IslandWindow(model: model)
    private let hotKey = HotKeyCenter()
    private var cancellables = Set<AnyCancellable>()
    private var hiddenForIsland = false
    private var pendingPillShow: DispatchWorkItem?

    func applicationWillFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        UserDefaults.standard.set(true, forKey: "ApplePersistenceIgnoreState")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        island.show()

        DispatchQueue.main.async {
            for w in NSApp.windows where !(w is NSPanel) { w.close() }
        }

        NotificationService.requestAuthorization()
        hotKey.register { [weak self] in self?.model.toggleRecording() }

        setupIslandBridge()

        // The pill and the island are mutually exclusive surfaces. When Auralink
        // is running the island owns the recording/finished UI, so the pill only
        // shows while fully idle (to start a recording). When Auralink isn't
        // running the pill manages everything itself, as before.
        Publishers.CombineLatest(model.$state, model.$justFinished)
            .receive(on: RunLoop.main)
            .sink { [weak self] state, justFinished in
                self?.syncPillVisibility(state: state, justFinished: justFinished)
            }
            .store(in: &cancellables)
    }

    // MARK: - Pill / Island Visibility

    private func syncPillVisibility(state: RecorderState, justFinished: Bool) {
        guard isAuralinkRunning else {
            // No island — the pill is the only surface; keep it visible.
            pendingPillShow?.cancel()
            if hiddenForIsland { hiddenForIsland = false }
            island.show()
            return
        }

        let busy = Self.isRecording(state) || justFinished
        if busy {
            pendingPillShow?.cancel()
            if !hiddenForIsland {
                hiddenForIsland = true
                island.hide()
            }
        } else {
            // The engine emits `.idle` immediately before `.finished` on stop. Delay
            // showing the pill so an incoming finish (which hides it again) doesn't
            // make the pill flash up — and doesn't end up showing the saved bar in
            // the pill instead of the island.
            pendingPillShow?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                guard !Self.isRecording(self.model.state), !self.model.justFinished else { return }
                self.hiddenForIsland = false
                self.island.show()
            }
            pendingPillShow = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
        }
    }

    // MARK: - Island command handler (called by IslandBridge)

    func executeIslandCommand(_ command: String) {
        switch command {
        case "stop":
            model.toggleRecording()
        case "togglePause":
            model.togglePause()
        case "screenshot":
            model.screenshot()
        case "toggleMic":
            model.toggleMic()
        case "toggleCamera":
            model.toggleCamera()
        case "toggleAnnotate":
            model.toggleAnnotate()
        case "revealFile":
            if let url = model.lastOutput {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
            // Revealing in Finder ends the finished flow — dismiss so the island
            // closes (otherwise its window keeps intercepting clicks) and the pill
            // returns.
            model.justFinished = false
            IslandBridge.shared.writeIdle()
        case "dismiss":
            // Clearing justFinished triggers syncPillVisibility, which restores
            // the pill (now that we're idle again).
            model.justFinished = false
            IslandBridge.shared.writeIdle()
        default:
            break
        }
    }

    // MARK: - Settings window

    func openSettingsWindow() {
        if let w = settingsWindow, w.isVisible {
            w.makeKeyAndOrderFront(nil)
            w.orderFrontRegardless()
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let view = SettingsView(model: model)
        let hosting = NSHostingController(rootView: view)
        let w = NSWindow(contentViewController: hosting)
        w.title = "VideoLoom 设置"
        w.styleMask = [.titled, .closable]
        w.isReleasedWhenClosed = false
        w.center()
        w.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        settingsWindow = w
        w.makeKeyAndOrderFront(nil)
        w.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Private

    private func setupIslandBridge() {
        let bridge = IslandBridge.shared
        bridge.bind(to: model)
        bridge.installPlugin()
        bridge.startWatchingCommands()
    }

    private var isAuralinkRunning: Bool {
        !NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.wudanwu.PingIsland"
        ).isEmpty
    }

    private static func isRecording(_ state: RecorderState) -> Bool {
        switch state {
        case .recording, .preparing, .stopping: return true
        default: return false
        }
    }
}
