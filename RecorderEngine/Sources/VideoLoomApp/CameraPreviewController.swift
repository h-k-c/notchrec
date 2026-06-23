import AppKit
@preconcurrency import AVFoundation
import Foundation
import RecorderEngine

/// A floating, circular, draggable live-camera window shown on screen during
/// recording (Loom-style). The screen recorder captures it naturally, so the
/// camera ends up in the output without any frame compositing — what you see on
/// screen is exactly what gets recorded.
///
/// Owns its own `AVCaptureSession` with a preview layer only (no data output);
/// the engine records the screen and never touches the camera in this model.
@MainActor
final class CameraPreviewController {

    private var panel: NSPanel?
    private var session: AVCaptureSession?
    /// Session start/stop is blocking, so it runs off the main thread.
    private let sessionQueue = DispatchQueue(label: "com.videoloom.camera-preview.session")

    var isShowing: Bool { panel != nil }

    /// Show the preview bubble for `deviceID` (nil = default camera) at `corner`
    /// of the recorded screen. Safe to call when already showing (no-op rebuild
    /// is avoided — callers should `hide()` first to switch devices).
    func show(
        deviceID: String?,
        corner: BubbleLayout.Corner,
        diameter: CGFloat = 190,
        margin: CGFloat = 28,
        on screen: NSScreen? = nil
    ) {
        guard panel == nil else { return }

        // Make sure we're authorized before building the session, otherwise the
        // bubble shows but stays black (and the user never sees a prompt).
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        switch status {
        case .authorized:
            break
        case .notDetermined:
            // First-run grant. Re-show on the default screen once authorized —
            // `NSScreen` isn't Sendable so we don't carry it into this closure;
            // the rare first-time case landing on the main screen is fine.
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard granted else { return }
                DispatchQueue.main.async {
                    self?.show(deviceID: deviceID, corner: corner,
                               diameter: diameter, margin: margin, on: nil)
                }
            }
            return
        default:
            return
        }

        let session = AVCaptureSession()
        guard let device = Self.resolveDevice(deviceID) else { return }
        guard let input = try? AVCaptureDeviceInput(device: device) else { return }
        guard session.canAddInput(input) else { return }
        session.addInput(input)

        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        // Selfie-mirror, matching the natural way people expect to see themselves.
        if let connection = preview.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }

        let bubble = CircularBubbleView(frame: NSRect(x: 0, y: 0, width: diameter, height: diameter))
        bubble.install(previewLayer: preview)

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: diameter, height: diameter),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = bubble
        panel.setFrameOrigin(Self.origin(for: corner, diameter: diameter, margin: margin, on: screen))
        panel.orderFrontRegardless()

        self.panel = panel
        self.session = session
        sessionQueue.async { session.startRunning() }
    }

    /// Tear down the preview window and stop the camera. Idempotent.
    func hide() {
        if let session {
            sessionQueue.async { session.stopRunning() }
        }
        session = nil
        panel?.orderOut(nil)
        panel = nil
    }

    // MARK: - Helpers

    /// Resolve a camera by unique ID, or the system default when nil.
    private static func resolveDevice(_ deviceID: String?) -> AVCaptureDevice? {
        guard let deviceID else { return AVCaptureDevice.default(for: .video) }
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
            mediaType: .video,
            position: .unspecified
        )
        return discovery.devices.first { $0.uniqueID == deviceID }
            ?? AVCaptureDevice.default(for: .video)
    }

    /// Bottom-left origin for the bubble in the given corner of `screen`'s
    /// visible frame (falls back to the main screen).
    private static func origin(
        for corner: BubbleLayout.Corner,
        diameter: CGFloat,
        margin: CGFloat,
        on screen: NSScreen?
    ) -> NSPoint {
        let frame = (screen ?? NSScreen.main)?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let minX = frame.minX + margin
        let maxX = frame.maxX - margin - diameter
        let minY = frame.minY + margin
        let maxY = frame.maxY - margin - diameter
        switch corner {
        case .topLeft:     return NSPoint(x: minX, y: maxY)
        case .topRight:    return NSPoint(x: maxX, y: maxY)
        case .bottomLeft:  return NSPoint(x: minX, y: minY)
        case .bottomRight: return NSPoint(x: maxX, y: minY)
        }
    }
}

/// Layer-backed circular container that hosts the camera preview layer and a
/// thin white ring, keeping both masked to a circle as the view resizes.
private final class CircularBubbleView: NSView {
    private var previewLayer: AVCaptureVideoPreviewLayer?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { nil }

    func install(previewLayer: AVCaptureVideoPreviewLayer) {
        self.previewLayer = previewLayer
        previewLayer.frame = bounds
        layer?.addSublayer(previewLayer)
        layoutCircle()
    }

    override func layout() {
        super.layout()
        layoutCircle()
    }

    private func layoutCircle() {
        let radius = min(bounds.width, bounds.height) / 2
        layer?.cornerRadius = radius
        layer?.borderWidth = 2
        layer?.borderColor = NSColor.white.withAlphaComponent(0.55).cgColor
        previewLayer?.frame = bounds
        previewLayer?.cornerRadius = radius
        previewLayer?.masksToBounds = true
    }
}
