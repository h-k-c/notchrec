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
    private var notchController: NotchWindowController?
    private var notchViewModel: NotchViewModel?
    private let hotKey = HotKeyCenter()
    private var cancellables = Set<AnyCancellable>()
    private var hiddenForIsland = false
    private var pendingPillShow: DispatchWorkItem?
    private var appIsSetup = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        UserDefaults.standard.set(true, forKey: "ApplePersistenceIgnoreState")
    }

    var activationWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // License check — show activation window if not activated.
        LicenseManager.shared.checkAccess()

        // Always observe activation state, even before unlocked.
        LicenseManager.shared.$showActivation
            .receive(on: RunLoop.main)
            .sink { [weak self] show in
                if show { self?.showActivationWindow() }
                else { self?.hideActivationWindow() }
            }
            .store(in: &cancellables)

        // When license becomes activated, kick off app setup.
        LicenseManager.shared.$status
            .receive(on: RunLoop.main)
            .sink { [weak self] status in
                if status == .activated { self?.setupApp() }
            }
            .store(in: &cancellables)

        if LicenseManager.shared.showActivation {
            showActivationWindow()
        }
        guard LicenseManager.shared.isUnlocked else { return }

        setupApp()
    }

    // MARK: - App Setup

    private func setupApp() {
        guard !appIsSetup else { return }
        appIsSetup = true
        applyDisplayMode()

        DispatchQueue.main.async { [weak self] in
            for w in NSApp.windows where !(w is NSPanel) && w != self?.activationWindow {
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
            island.show()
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
            return
        }
        let view = SettingsView(model: model)
        let hosting = NSHostingController(rootView: view)
        let w = NSWindow(contentViewController: hosting)
        w.title = L.videoLoomSettings
        w.styleMask = [.titled, .closable]
        w.isReleasedWhenClosed = false
        w.center()
        w.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        settingsWindow = w
        w.makeKeyAndOrderFront(nil)
        w.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Reopen

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !LicenseManager.shared.isUnlocked {
            showActivationWindow()
        } else {
            island.show()
        }
        return true
    }

    // MARK: - Activation Window

    private func showActivationWindow() {
        if let w = activationWindow {
            w.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let hosting = NSHostingController(rootView: ActivationView())
        let w = NSWindow(contentViewController: hosting)
        w.title = "Activate VideoLoom"
        w.styleMask = [.titled, .closable]
        w.isReleasedWhenClosed = false
        w.setFrame(NSRect(x: 0, y: 0, width: 400, height: 420), display: false)
        // Center on the main screen (not external)
        if let mainScreen = NSScreen.main {
            w.setFrameOrigin(NSPoint(
                x: mainScreen.frame.midX - w.frame.width / 2,
                y: mainScreen.frame.midY - w.frame.height / 2
            ))
        } else {
            w.center()
        }
        activationWindow = w
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func hideActivationWindow() {
        activationWindow?.orderOut(nil)
        activationWindow = nil
    }

    // MARK: - Private

}
