import AppKit
@preconcurrency import AVFoundation
import CoreImage.CIFilterBuiltins
import Foundation
import RecorderEngine
import Vision

/// A floating, draggable live-camera window shown on screen during recording.
/// The screen recorder captures it naturally, so the camera ends up in the
/// output without any frame compositing — what you see on screen is exactly
/// what gets recorded.
///
/// Two styles:
/// - `.bubble`: circular Loom-style preview (`AVCaptureVideoPreviewLayer`, no
///   data output — the engine records the screen and never touches the camera).
/// - `.rect`: rounded-rectangle preview — the camera fills the whole window
///   edge to edge with soft corners, for an immersive full-frame look.
/// - `.cutout`: the person is segmented from the camera background per frame
///   (Vision) and shown with no frame or border, like macOS Presenter Overlay.
@MainActor
final class CameraPreviewController {

    private var panel: NSPanel?
    private var session: AVCaptureSession?
    private var cutoutProcessor: PersonCutoutProcessor?
    /// Session start/stop is blocking, so it runs off the main thread.
    private let sessionQueue = DispatchQueue(label: "com.videoloom.camera-preview.session")

    var isShowing: Bool { panel != nil }

    /// Show the camera overlay for `deviceID` (nil = default camera) at `corner`
    /// of the recorded screen. Safe to call when already showing (no-op rebuild
    /// is avoided — callers should `hide()` first to switch devices).
    /// `diameter` sizes the bubble directly; the cutout panel derives from it.
    func show(
        deviceID: String?,
        style: CameraStyle = .bubble,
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
                    self?.show(deviceID: deviceID, style: style, corner: corner,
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

        let content: NSView
        let size: NSSize
        var hasShadow = true

        switch style {
        case .bubble:
            let preview = AVCaptureVideoPreviewLayer(session: session)
            preview.videoGravity = .resizeAspectFill
            // Selfie-mirror, matching the natural way people expect to see themselves.
            if let connection = preview.connection, connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }
            let bubble = CircularBubbleView(frame: NSRect(x: 0, y: 0, width: diameter, height: diameter))
            bubble.install(previewLayer: preview)
            content = bubble
            size = NSSize(width: diameter, height: diameter)

        case .rect:
            let preview = AVCaptureVideoPreviewLayer(session: session)
            preview.videoGravity = .resizeAspectFill
            // Selfie-mirror, matching the natural way people expect to see themselves.
            if let connection = preview.connection, connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }
            let rect = RoundedRectCameraView(frame: NSRect(x: 0, y: 0, width: diameter, height: diameter))
            rect.install(previewLayer: preview)
            content = rect
            size = NSSize(width: diameter, height: diameter)

        case .cutout:
            guard let cutout = makeCutoutView(session: session, diameter: diameter) else { return }
            content = cutout.view
            size = cutout.size
            // A window shadow would trace the (rectangular) panel, betraying the
            // invisible frame around the cutout.
            hasShadow = false
        }

        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = hasShadow
        panel.level = .floating
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = content
        panel.setFrameOrigin(Self.origin(for: corner, size: size, margin: margin, on: screen))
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
        cutoutProcessor = nil
        panel?.orderOut(nil)
        panel = nil
    }

    // MARK: - Cutout assembly

    private func makeCutoutView(
        session: AVCaptureSession,
        diameter: CGFloat
    ) -> (view: NSView, size: NSSize)? {
        // Fixed, known aspect so the panel can match it exactly — the person
        // then sits on the panel's bottom edge with no letterboxing.
        if session.canSetSessionPreset(.hd1280x720) {
            session.sessionPreset = .hd1280x720
        }

        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        output.alwaysDiscardsLateVideoFrames = true
        guard session.canAddOutput(output) else { return nil }
        session.addOutput(output)

        // Selfie-mirror at the connection level — free, unlike a CI transform.
        if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }

        let width = diameter * 2.2
        let size = NSSize(width: width, height: width * 9 / 16)
        let view = PersonCutoutView(frame: NSRect(origin: .zero, size: size))

        let processor = PersonCutoutProcessor()
        output.setSampleBufferDelegate(processor, queue: processor.processQueue)
        processor.onFrame = { [weak view] image in
            DispatchQueue.main.async { view?.display(image) }
        }
        cutoutProcessor = processor

        return (view, size)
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

    /// Bottom-left origin for the overlay in the given corner of `screen`'s
    /// visible frame (falls back to the main screen).
    private static func origin(
        for corner: BubbleLayout.Corner,
        size: NSSize,
        margin: CGFloat,
        on screen: NSScreen?
    ) -> NSPoint {
        let frame = (screen ?? NSScreen.main)?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let minX = frame.minX + margin
        let maxX = frame.maxX - margin - size.width
        let minY = frame.minY + margin
        let maxY = frame.maxY - margin - size.height
        switch corner {
        case .topLeft:     return NSPoint(x: minX, y: maxY)
        case .topRight:    return NSPoint(x: maxX, y: maxY)
        case .bottomLeft:  return NSPoint(x: minX, y: minY)
        case .bottomRight: return NSPoint(x: maxX, y: minY)
        }
    }
}

/// Segments the person out of each camera frame (Vision person segmentation)
/// and hands back a CGImage whose background is fully transparent. Runs on its
/// own serial queue; frames arriving while one is still processing are dropped
/// by AVFoundation (`alwaysDiscardsLateVideoFrames`).
private final class PersonCutoutProcessor: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {

    let processQueue = DispatchQueue(label: "com.videoloom.camera-cutout.process")
    /// Called on `processQueue` with the composited frame.
    var onFrame: ((CGImage) -> Void)?

    private let request: VNGeneratePersonSegmentationRequest = {
        let r = VNGeneratePersonSegmentationRequest()
        // .balanced sustains live frame rates while keeping clean edges;
        // .accurate is offline-quality but too slow for 30 fps.
        r.qualityLevel = .balanced
        r.outputPixelFormat = kCVPixelFormatType_OneComponent8
        return r
    }()
    private let ciContext = CIContext()

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])
        guard (try? handler.perform([request])) != nil,
              let maskBuffer = request.results?.first?.pixelBuffer else { return }

        let frame = CIImage(cvPixelBuffer: pixelBuffer)
        var mask = CIImage(cvPixelBuffer: maskBuffer)
        // The mask comes back at the model's resolution, not the frame's.
        mask = mask.transformed(by: CGAffineTransform(
            scaleX: frame.extent.width / mask.extent.width,
            y: frame.extent.height / mask.extent.height
        ))

        let blend = CIFilter.blendWithMask()
        blend.inputImage = frame
        blend.backgroundImage = CIImage.empty()
        blend.maskImage = mask

        guard let composited = blend.outputImage,
              let cgImage = ciContext.createCGImage(composited, from: frame.extent) else { return }
        onFrame?(cgImage)
    }
}

/// Layer-backed view that displays the composited cutout frames. Transparent
/// wherever the segmentation mask is empty, so only the person is visible.
private final class PersonCutoutView: NSView {

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.contentsGravity = .resizeAspect
        layer?.isOpaque = false
    }

    required init?(coder: NSCoder) { nil }

    func display(_ image: CGImage) {
        layer?.contents = image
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

/// Layer-backed rounded-rectangle container for the immersive camera style:
/// the video fills the whole window edge to edge (no dead space) and is
/// clipped by soft squircle-like corners, with the same hairline ring as the
/// bubble so the overlay stays legible on any background.
private final class RoundedRectCameraView: NSView {
    /// Corner radius as a fraction of the side length — a soft squircle.
    private static let cornerFraction: CGFloat = 0.22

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
        layoutRect()
    }

    override func layout() {
        super.layout()
        layoutRect()
    }

    private func layoutRect() {
        let radius = min(bounds.width, bounds.height) * Self.cornerFraction
        layer?.cornerRadius = radius
        layer?.borderWidth = 2
        layer?.borderColor = NSColor.white.withAlphaComponent(0.55).cgColor
        previewLayer?.frame = bounds
        previewLayer?.cornerRadius = radius
        previewLayer?.masksToBounds = true
    }
}
