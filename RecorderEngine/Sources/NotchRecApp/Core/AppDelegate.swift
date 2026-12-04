import AppKit
import Combine
import RecorderEngine
import Sparkle
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {

    static weak var shared: AppDelegate?

    let model = RecorderViewModel()
    private var settingsWindow: NSWindow?

    private lazy var island = IslandWindow(model: model)
    private var notchController: NotchWindowController?
    private var notchViewModel: NotchViewModel?
    private let hotKey = HotKeyCenter()
    private var cancellables = Set<AnyCancellable>()
    /// Sparkle's standard updater. Checks SUFeedURL on launch and daily; the
    /// feed and the EdDSA public key live in Info.plist.
    private var updaterController: SPUStandardUpdaterController?
    private var hiddenForIsland = false
    private var pendingPillShow: DispatchWorkItem?
    private var appIsSetup = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        UserDefaults.standard.set(true, forKey: "ApplePersistenceIgnoreState")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupApp()
    }

    // MARK: - App Setup

    private func setupApp() {
        guard !appIsSetup else { return }
        appIsSetup = true
        applyDisplayMode()

        updaterController = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )


        DispatchQueue.main.async { [weak self] in
            for w in NSApp.windows where !(w is NSPanel) {
                w.close()
            }
        }

        NotificationService.requestAuthorization()
        hotKey.register { [weak self] in self?.model.toggleRecording() }

        // Observe display mode / screen target changes
        model.$settings
            .map { ($0.islandDisplayMode, $0.islandScreenTarget) }
            .removeDuplicates(by: ==)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.applyDisplayMode()
            }
            .store(in: &cancellables)

        // Observe screen connect / disconnect
        NotificationCenter.default
            .publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.handleScreenChange() }
            .store(in: &cancellables)

        // Refresh source lists when app becomes active (covers reopen, wake, etc.)
        NotificationCenter.default
            .publisher(for: NSApplication.didBecomeActiveNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor in await self?.model.refreshSources() }
            }
            .store(in: &cancellables)

        // Sync pill visibility in pill mode
        Publishers.CombineLatest(model.$state, model.$justFinished)
            .receive(on: RunLoop.main)
            .sink { [weak self] state, justFinished in
                self?.syncPillVisibility(state: state, justFinished: justFinished)
            }
            .store(in: &cancellables)
    }

    // MARK: - Display Mode

    private func applyDisplayMode() {
        let mode = model.settings.islandDisplayMode
        switch mode {
        case .notch:
            // Always tear down first so screen-target changes take effect.
            teardownNotchMode()
            setupNotchMode()
            // Show pill during idle so user has access to controls.
            // The pill will be hidden when recording starts (notch takes over).
            syncPillVisibility(state: model.state, justFinished: model.justFinished)
        case .pill:
            teardownNotchMode()
            // Go through syncPillVisibility() rather than island.show() so the
            // "settings window is open, keep overlays away" rule applies to
            // both modes equally. Calling show() directly made the pill vanish
            // when switching to 灵动岛 but pop back when switching to 药丸.
            syncPillVisibility(state: model.state, justFinished: model.justFinished)
        }
    }

    private func setupNotchMode() {
        guard notchController == nil else { return }
        guard let screen = currentIslandScreen() else { return }

        // Compute safe area top inset from auxiliary areas (notch detection).
        // The auxiliary top left/right areas represent the safe region on each side
        // of the physical notch. Their height equals the notch height.
        let safeAreaTop: CGFloat = screen.auxiliaryTopLeftArea?.height ?? 0

        let notchMetrics = ScreenNotchMetrics.detect(
            screenFrame: screen.frame,
            safeAreaTop: safeAreaTop,
            auxiliaryTopLeftWidth: screen.auxiliaryTopLeftArea?.width,
            auxiliaryTopRightWidth: screen.auxiliaryTopRightArea?.width
        )

        let deviceNotchRect = CGRect(
            x: screen.frame.midX - notchMetrics.size.width / 2,
            y: screen.frame.maxY - notchMetrics.closedHeight,
            width: notchMetrics.size.width,
            height: notchMetrics.closedHeight
        )

        let vm = NotchViewModel(
            deviceNotchRect: deviceNotchRect,
            screenRect: screen.frame,
            windowHeight: 750,
            hasPhysicalNotch: notchMetrics.hasPhysicalNotch,
            model: model
        )
        self.notchViewModel = vm

        let controller = NotchWindowController(
            screen: screen,
            viewModel: vm,
            performBootAnimation: false
        )
        // Don't show the window on startup — it will appear when recording starts.
        // The window controller observes viewModel.shouldHide to toggle visibility.
        self.notchController = controller
    }

    private func teardownNotchMode() {
        notchController?.window?.orderOut(nil)
        notchController = nil
        notchViewModel = nil
    }

    // MARK: - Pill Visibility

    private func syncPillVisibility(state: RecorderState, justFinished: Bool) {
        pendingPillShow?.cancel()

        // The pill lives at `.popUpMenu` level, so it always floats above the
        // (normal-level) settings window and covers its lower controls. While
        // settings is open, keep the pill out of the way.
        let mode = model.settings.islandDisplayMode

        switch mode {
        case .pill:
            // Pill mode: always show the pill.
            if hiddenForIsland { hiddenForIsland = false }
            island.show()

        case .notch:
            // Notch mode: show pill when idle (user needs controls),
            // hide pill when recording (notch takes over).
            switch state {
            case .recording, .preparing, .stopping:
                island.hide()
            case .idle, .error:
                if !justFinished {
                    island.show()
                } else {
                    island.hide()
                }
            }
        }
    }

    // MARK: - Screen Selection

    /// Returns the screen the notch should appear on based on user preference.
    private func currentIslandScreen() -> NSScreen? {
        switch model.settings.islandScreenTarget {
        case .builtin:
            return NSScreen.screens.first ?? NSScreen.main
        case .external:
            if let external = NSScreen.screens.first(where: { !$0.isBuiltin }) {
                return external
            }
            // Fallback to built-in if no external screen is connected.
            return NSScreen.screens.first ?? NSScreen.main
        }
    }

    /// Re-apply notch mode when screens are connected or disconnected.
    private func handleScreenChange() {
        // Refresh displays / windows / apps so the setup bar is never stale.
        Task { @MainActor in await model.refreshSources() }
        guard model.settings.islandDisplayMode == .notch else { return }
        teardownNotchMode()
        setupNotchMode()
        syncPillVisibility(state: model.state, justFinished: model.justFinished)
    }

    // MARK: - Settings window

    func openSettingsWindow() {
        if let w = settingsWindow, w.isVisible {
            w.makeKeyAndOrderFront(nil)
            w.orderFrontRegardless()
            NSApp.activate(ignoringOtherApps: true)
            island.hide()
            return
        }
        let view = SettingsView(model: model)
        let hosting = NSHostingController(rootView: view)
        let w = NSWindow(contentViewController: hosting)
        w.delegate = self
        w.title = L.notchRecSettings
        w.styleMask = [.titled, .closable]
        w.isReleasedWhenClosed = false
        w.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        settingsWindow = w
        w.center()
        w.makeKeyAndOrderFront(nil)
        w.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        // Settings closed — nothing else to unwind: the overlays were never
        // touched (the settings window simply sits above them).
    }

    // MARK: - Reopen

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        island.show()
        return true
    }

    // MARK: - Private

}
