import AppKit
import Combine
import SwiftUI

/// Controls the notch window positioning and lifecycle.
/// Simplified from PingIsland — drives recording UI directly
/// without the plugin system.
class NotchWindowController: NSWindowController {
    let viewModel: NotchViewModel
    let targetScreen: NSScreen
    private var cancellables = Set<AnyCancellable>()

    init(
        screen: NSScreen,
        viewModel: NotchViewModel,
        performBootAnimation: Bool
    ) {
        self.viewModel = viewModel
        self.targetScreen = screen

        // Window starts at closed notch size — exactly matches visual content.
        let closedSize = viewModel.closedSize
        let closedFrame = NSRect(
            x: screen.frame.midX - closedSize.width / 2,
            y: screen.frame.maxY - closedSize.height,
            width: closedSize.width,
            height: closedSize.height
        )

        let notchWindow = NotchPanel(
            contentRect: closedFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        super.init(window: notchWindow)

        let hostingController = NotchViewController(viewModel: viewModel)
        notchWindow.contentViewController = hostingController
        notchWindow.setFrame(closedFrame, display: true)

        // Observe changes that affect window frame & event handling
        Publishers.CombineLatest3(viewModel.$status, viewModel.$shouldHide, viewModel.$openedMeasuredHeight)
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak notchWindow] _, _, _ in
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

    /// Resize window frame to exactly match the visible notch content.
    /// No transparent margins outside the visual area = no click blocking.
    private func updateWindowFrame(window: NotchPanel) {
        let screen = window.screen ?? targetScreen

        // Frame dimensions must match the SwiftUI visual area exactly:
        //   - Closed: no extra padding in NotchView → closedSize
        //   - Opened: .padding(.horizontal, 10) + .padding(.bottom, 6)
        let targetSize: CGSize
        switch viewModel.status {
        case .opened:
            if viewModel.isStaticPanel {
                // External screen: compact notch bar.
                let sz = viewModel.closedSize
                targetSize = CGSize(width: sz.width, height: 48)
            } else {
                let panelSize = viewModel.openedSize
                targetSize = CGSize(
                    width: panelSize.width + 20,
                    height: panelSize.height + 6
                )
            }
        case .closed, .popping:
            targetSize = viewModel.closedSize
        }

        let boundedSize = CGSize(
            width: max(targetSize.width, 50),
            height: max(targetSize.height, 50)
        )
        let newFrame = NSRect(
            x: screen.frame.midX - boundedSize.width / 2,
            y: screen.frame.maxY - boundedSize.height,
            width: boundedSize.width,
            height: boundedSize.height
        )

        guard window.frame != newFrame else { return }
        window.setFrame(newFrame, display: true, animate: false)
    }

    private func updateWindowPresentation(window: NotchPanel) {
        // Always resize first to keep the window tight around content
        updateWindowFrame(window: window)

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
