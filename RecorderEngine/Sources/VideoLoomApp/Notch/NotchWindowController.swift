import AppKit
import Combine
import SwiftUI

/// Controls the notch window positioning and lifecycle.
/// Simplified from PingIsland — drives recording UI directly
/// without the plugin system.
class NotchWindowController: NSWindowController {
    let viewModel: NotchViewModel
    private var cancellables = Set<AnyCancellable>()

    init(
        screen: NSScreen,
        viewModel: NotchViewModel,
        performBootAnimation: Bool
    ) {
        self.viewModel = viewModel

        // Use a compact window that only covers the notch area,
        // not the full screen width. This greatly improves rendering performance.
        // Window size: wide enough for expanded panel + padding.
        let expandedWidth: CGFloat = 420
        let expandedHeight: CGFloat = 300
        let windowFrame = NSRect(
            x: screen.frame.midX - expandedWidth / 2,
            y: screen.frame.maxY - expandedHeight,
            width: expandedWidth,
            height: expandedHeight
        )

        let notchWindow = NotchPanel(
            contentRect: windowFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        super.init(window: notchWindow)

        let hostingController = NotchViewController(viewModel: viewModel)
        notchWindow.contentViewController = hostingController
        notchWindow.setFrame(windowFrame, display: true)

        // Toggle mouse event handling based on notch state OR hide state
        Publishers.CombineLatest(viewModel.$status, viewModel.$shouldHide)
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak notchWindow] _ in
                guard let self, let notchWindow else { return }
                self.updateWindowPresentation(window: notchWindow)
            }
            .store(in: &cancellables)

        // Start with ignoring mouse events (closed state)
        notchWindow.ignoresMouseEvents = true
        updateWindowPresentation(window: notchWindow)

        if performBootAnimation {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.viewModel.performBootAnimation()
            }
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func updateWindowPresentation(window: NotchPanel) {
        let shouldHide = viewModel.shouldHideWindowPresentation

        if shouldHide {
            window.ignoresMouseEvents = true
            if window.isVisible {
                window.orderOut(nil)
            }
            return
        }

        if !window.isVisible {
            window.orderFront(nil)
        }

        switch viewModel.status {
        case .opened:
            window.ignoresMouseEvents = false
            NSApp.activate(ignoringOtherApps: false)
            window.makeKey()

        case .closed, .popping:
            window.ignoresMouseEvents = true
        }
    }
}
