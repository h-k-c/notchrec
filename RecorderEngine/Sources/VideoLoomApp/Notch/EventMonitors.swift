import AppKit
import Combine

/// Singleton that aggregates all event monitors.
/// Simplified from PingIsland — no energy governor.
@MainActor
final class EventMonitors {
    static let shared = EventMonitors()

    let mouseLocation = CurrentValueSubject<CGPoint, Never>(.zero)
    let mouseDown = PassthroughSubject<NSEvent, Never>()
    let mouseDragged = PassthroughSubject<NSEvent, Never>()
    let mouseUp = PassthroughSubject<NSEvent, Never>()

    private var mouseMoveMonitor: EventMonitoring?
    private var mouseDownMonitor: EventMonitoring?
    private var mouseDraggedMonitor: EventMonitoring?
    private var mouseUpMonitor: EventMonitoring?
    private var cancellables = Set<AnyCancellable>()

    private init() {
        observeLifecycle()
        restartMonitoring()
    }

    private func observeLifecycle() {
        let nc = NotificationCenter.default
        let wnc = NSWorkspace.shared.notificationCenter

        nc.publisher(for: NSApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in self?.restartMonitoring() }
            .store(in: &cancellables)

        nc.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.restartMonitoring() }
            .store(in: &cancellables)

        wnc.publisher(for: NSWorkspace.didWakeNotification)
            .sink { [weak self] _ in self?.restartMonitoring() }
            .store(in: &cancellables)

        wnc.publisher(for: NSWorkspace.sessionDidBecomeActiveNotification)
            .sink { [weak self] _ in self?.restartMonitoring() }
            .store(in: &cancellables)
    }

    func restartMonitoring() {
        stopMonitoring()
        setupMonitors()
        mouseLocation.send(NSEvent.mouseLocation)
    }

    private func setupMonitors() {
        mouseMoveMonitor = EventMonitor(mask: .mouseMoved) { [weak self] _ in
            guard let self else { return }
            self.mouseLocation.send(NSEvent.mouseLocation)
        }
        mouseMoveMonitor?.start()

        mouseDownMonitor = EventMonitor(mask: .leftMouseDown) { [weak self] event in
            self?.mouseDown.send(event)
        }
        mouseDownMonitor?.start()

        mouseDraggedMonitor = EventMonitor(mask: .leftMouseDragged) { [weak self] event in
            guard let self else { return }
            self.mouseLocation.send(NSEvent.mouseLocation)
            self.mouseDragged.send(event)
        }
        mouseDraggedMonitor?.start()

        mouseUpMonitor = EventMonitor(mask: .leftMouseUp) { [weak self] event in
            self?.mouseUp.send(event)
        }
        mouseUpMonitor?.start()
    }

    private func stopMonitoring() {
        mouseMoveMonitor?.stop(); mouseMoveMonitor = nil
        mouseDownMonitor?.stop(); mouseDownMonitor = nil
        mouseDraggedMonitor?.stop(); mouseDraggedMonitor = nil
        mouseUpMonitor?.stop(); mouseUpMonitor = nil
    }
}
