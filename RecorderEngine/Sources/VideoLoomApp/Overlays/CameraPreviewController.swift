import AppKit
@preconcurrency import AVFoundation
import CoreImage.CIFilterBuiltins
import CoreMedia
import Foundation
import RecorderEngine
import Vision

/// A floating, draggable live-camera window shown on screen during recording.
/// The screen recorder captures it naturally, so the camera ends up in the
/// output without any frame compositing — what you see on screen is exactly
/// what gets recorded.
///
/// Three styles:
/// - `.bubble`: circular Loom-style preview (`AVCaptureVideoPreviewLayer`, no
///   data output — the engine records the screen and never touches the camera).
/// - `.rect`: frosted-glass lens — the camera video floats at its native
///   aspect (16:9 for most webcams) inside a large-radius frosted glass card
///   that blurs the screen behind it. Matching the window to the camera's
///   aspect ratio means no cropping/zooming.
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
            // Size the glass card to the camera's real aspect ratio, so the
            // fill gravity doesn't crop or zoom the image (16:9 stays 16:9).
            let lens = LensCameraView(videoDiameter: diameter,
                                      aspectRatio: Self.videoAspect(for: device))
            lens.install(previewLayer: preview)
            content = lens
            size = lens.cardSize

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

    /// The camera's native aspect ratio (width / height) from its active
    /// format — 16:9 for most webcams. Used to size the lens card so the
    /// preview needs no crop. Falls back to 16:9 if unknown.
    private static func videoAspect(for device: AVCaptureDevice) -> CGFloat {
        let dims = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
        guard dims.width > 0, dims.height > 0 else { return 16.0 / 9.0 }
        return CGFloat(dims.width) / CGFloat(dims.height)
    }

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

/// Frosted-glass "lens" card (the 磨砂透镜 look popular in talking-head screen
/// recordings): the camera video floats at its native aspect ratio inside a
/// large-radius frosted glass frame that blurs the screen behind it. Because
/// the video window matches the camera's aspect (16:9 for most webcams),
/// `.resizeAspectFill` fills it without cropping — no zoomed-in face.
private final class LensCameraView: NSVisualEffectView {
    /// Corner radius of the glass card as a fraction of its short edge —
    /// big enough to read as a lens housing, not a plain rectangle.
    private static let glassCornerFraction: CGFloat = 0.30
    /// Soft corner radius of the video inset, as a fraction of video height.
    private static let videoCornerFraction: CGFloat = 0.16
    /// Frosted margin around the video, as a fraction of video width (min 10 pt).
    private static let paddingFraction: CGFloat = 0.075
    private static let minPadding: CGFloat = 10

    /// Final window size for this card — used to size the panel.
    let cardSize: NSSize

    private let videoRect: NSRect
    private var previewLayer: AVCaptureVideoPreviewLayer?

    init(videoDiameter diameter: CGFloat, aspectRatio aspect: CGFloat = 16.0 / 9.0) {
        let videoW = diameter
        let videoH = videoW / max(aspect, 0.1)
        let pad = max(Self.minPadding, videoW * Self.paddingFraction)
        let cardW = videoW + pad * 2
        let cardH = videoH + pad * 2
        cardSize = NSSize(width: cardW, height: cardH)
        videoRect = NSRect(x: pad, y: pad, width: videoW, height: videoH)

        super.init(frame: NSRect(origin: .zero, size: cardSize))

        // The frosted glass itself: blur whatever the screen shows behind the
        // card. `.hudWindow` is the classic dark 磨砂 material that makes the
        // white video ring pop on any background.
        material = .hudWindow
        blendingMode = .behindWindow
        state = .active

        wantsLayer = true
        let radius = min(cardW, cardH) * Self.glassCornerFraction
        layer?.cornerRadius = radius
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.white.withAlphaComponent(0.40).cgColor
    }

    required init?(coder: NSCoder) { nil }

    func install(previewLayer: AVCaptureVideoPreviewLayer) {
        self.previewLayer = previewLayer
        previewLayer.frame = videoRect
        previewLayer.cornerRadius = videoRect.height * Self.videoCornerFraction
        previewLayer.masksToBounds = true
        previewLayer.borderWidth = 1.5
        previewLayer.borderColor = NSColor.white.withAlphaComponent(0.60).cgColor
        layer?.addSublayer(previewLayer)
    }

    override func layout() {
        super.layout()
        // Keep the glass corners and video inset correct if the panel ever resizes.
        let radius = min(bounds.width, bounds.height) * Self.glassCornerFraction
        layer?.cornerRadius = radius
        previewLayer?.frame = videoRect
    }
}
