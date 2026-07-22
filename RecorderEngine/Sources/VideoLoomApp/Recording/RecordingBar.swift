import AppKit
import RecorderEngine
import SwiftUI

// MARK: - Recording bar

struct RecordingBar: View {
    @ObservedObject var model: RecorderViewModel
    @State private var minimized = true
    @State private var shutterFlash = false

    private var paused: Bool { model.paused }
    private var liveColor: Color { paused ? Theme.orange : Theme.red }

    var body: some View {
        HStack(spacing: 4) {   // Stitch: gap-element-gap = 4px
            SourceIcon(systemName: sourceGlyph, appIcon: sourceIcon, accent: Theme.blue, isActive: true)
            PillDivider()
            recIndicator
            Timecode(seconds: model.elapsed, size: 18)
            if !minimized {
                PillDivider()
                MicMeter(active: model.deviceConfig.micEnabled)
            }
            if let bytes = model.diskWarningBytes {
                lowDiskBadge(bytes)
            }
            controls
        }
        .padding(.horizontal, 8)   // Stitch: container-padding = 8px
        .frame(height: 48)          // Stitch: control-bar-height = 48px
        // Stitch: glass-pill + bg-white/80 (recording bar is more opaque than setup bar)
        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.10)))
        .pillGlass()
        .overlay(
            Capsule(style: .continuous)
                .fill(.white)
                .opacity(shutterFlash ? 0.8 : 0)
                .allowsHitTesting(false)
        )
        .animation(Theme.morph, value: minimized)
        .onChange(of: model.shotToken) { _, _ in fireShutter() }
    }

    private func fireShutter() {
        shutterFlash = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            withAnimation(.easeOut(duration: 0.32)) { shutterFlash = false }
        }
    }

    // MARK: - Source Helpers

    private var sourceGlyph: String {
        switch model.sourceSelection.kind {
        case .display: return "display"
        case .region: return "crop"
        case .window, .application: return "macwindow"
        }
    }

    private var sourceIcon: NSImage? {
        switch model.sourceSelection.kind {
        case .display, .region: return nil
        case .application: return appIcon(for: model.sourceSelection.appBundleID)
        case .window:
            let bundle = model.windows.first(where: { $0.id == model.sourceSelection.windowID })?.bundleID
            return appIcon(for: bundle)
        }
    }

    // MARK: - Subviews

    private var recIndicator: some View {
        HStack(spacing: 6) {
            PulsingDot(color: liveColor, pulsing: !paused, size: 9)
            if !minimized {
                Text(paused ? "PAUSED" : "REC")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(liveColor)
                    .transition(.opacity.combined(with: .move(edge: .leading)))
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 2)
    }

    private func lowDiskBadge(_ bytes: Int64) -> some View {
        Image(systemName: "externaldrive.fill.badge.exclamationmark")
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.orange)
            .padding(.horizontal, 5)
            .help(L.recordingLowDisk(bytes / 1_000_000))
    }

    // MARK: - Controls

    private var controls: some View {
        HStack(spacing: 4) {   // Stitch: gap-unit = 4px
            CircleControl(systemName: paused ? "play.fill" : "pause.fill") { model.togglePause() }
            CircleControl(systemName: model.deviceConfig.micEnabled ? "mic.fill" : "mic.slash.fill") { model.toggleMic() }
            if !minimized {
                // Stitch: screenshot → Material "screenshot" icon ≈ iphone outline
                ScreenshotButton(thumbnail: model.shotThumbnail) { model.screenshot() }
                // Stitch: edit → pencil
                CircleControl(systemName: "pencil", active: model.annotating) { model.toggleAnnotate() }
                // Camera toggle (off only during recording — starting a new
                // AVCaptureSession mid-stream triggers GPU contention on macOS 26).
                if model.deviceConfig.cameraEnabled {
                    CircleControl(systemName: "video.fill", accent: Theme.cyan) {
                        model.deviceConfig.cameraEnabled = false
                    }
                } else {
                    CircleControl(systemName: "video.slash.fill") {
                        model.deviceConfig.cameraEnabled = true
                    }
                }
            }
            // Stitch: close_fullscreen → arrow.down.right.and.arrow.up.left (expanded state)
            CircleControl(systemName: minimized ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left") {
                minimized.toggle()
            }
            CircleControl(systemName: "stop.fill", stop: true) { model.toggleRecording() }
        }
        .padding(.leading, 2)
    }
}

// MARK: - Screenshot button

private struct ScreenshotButton: View {
    let thumbnail: NSImage?
    let action: () -> Void

    private enum Layout {
        static let thumbnailSize: CGFloat = 22
        static let cornerRadius: CGFloat = 5
        static let springResponse: Double = 0.34
        static let springDamping: Double = 0.62
        static let appearScale: Double = 2.2
    }

    var body: some View {
        // Stitch: Material "screenshot" icon (device frame) ≈ SF Symbol iphone
        CircleControl(systemName: "iphone", action: action)
            .overlay {
                if let thumbnail {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                        .frame(width: Layout.thumbnailSize, height: Layout.thumbnailSize)
                        .clipShape(RoundedRectangle(cornerRadius: Layout.cornerRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: Layout.cornerRadius, style: .continuous)
                                .strokeBorder(.white, lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                        .transition(.scale(scale: Layout.appearScale).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
            .animation(.spring(response: Layout.springResponse, dampingFraction: Layout.springDamping),
                       value: thumbnail != nil)
    }
}

// MARK: - Finished ("saved") bar

struct FinishedBar: View {
    @ObservedObject var model: RecorderViewModel

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.green)
            Text(L.recordingSavedLabel).font(.system(size: 13)).foregroundStyle(Theme.inkDim)
            Text(model.lastOutput?.lastPathComponent ?? "recording.mp4")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
            FinishedOpenButton(url: model.lastOutput)
            FinishedDismissButton { model.justFinished = false }
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
        .pillGlass()
        // Stitch: border-[#bbf7d0] = light green border
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Color(red: 0.733, green: 0.969, blue: 0.816), lineWidth: 1) // #bbf7d0
        )
    }
}

private struct FinishedOpenButton: View {
    let url: URL?
    var body: some View {
        Button(L.recordingOpenFile) {
            if let url { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
        .buttonStyle(.plain)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 14).frame(height: 30)
        .background(Capsule().fill(Theme.blue))
    }
}

private struct FinishedDismissButton: View {
    let action: () -> Void
    var body: some View {
        Button(L.recordingDone, action: action)
            .buttonStyle(.plain)
            .font(.system(size: 13))
            .foregroundStyle(Theme.inkDim)
            .padding(.horizontal, 12).frame(height: 30)
            .background(Capsule().fill(Color.black.opacity(0.06)))
    }
}
