import AppKit
import RecorderEngine
import SwiftUI

// MARK: - Recording bar

struct RecordingBar: View {
    @ObservedObject var model: RecorderViewModel
    /// Recording starts in the compact form (just source · timer · pause · mic ·
    /// stop). The ↖↘ button expands it to reveal the REC meter and extra tools.
    @State private var minimized = true
    /// Quick white "shutter" flash over the pill, fired on each screenshot.
    @State private var shutterFlash = false

    private var paused: Bool { model.paused }
    /// Drives the breathing "live" border.
    @State private var breathe = false

    /// Red while live, amber while paused — the colour the whole bar leans into.
    private var liveColor: Color { paused ? Theme.orange : Theme.red }

    var body: some View {
        HStack(spacing: 2) {
            // What's being recorded — the source's app icon or a screen glyph.
            SourceIcon(systemName: sourceGlyph, appIcon: sourceIcon, accent: Theme.blue, isActive: true)

            PillDivider()

            // The live signal is always present now — the dot + REC/PAUSED is the
            // heartbeat of the recording state, not something hidden when compact.
            recIndicator

            // Hero timecode: larger while recording so it's the clear focal point.
            Timecode(seconds: shownElapsed, size: 22)

            if !minimized {
                PillDivider()
                MicMeter(active: model.micEnabled)
            }

            if let bytes = model.diskWarningBytes {
                lowDiskBadge(bytes)
            }

            controls
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
        .pillGlass()
        // "Live" wash — a faint tint of the state colour over the glass.
        .overlay(
            Capsule(style: .continuous)
                .fill(liveColor.opacity(0.07))
                .allowsHitTesting(false)
        )
        // Breathing state border so the pill reads as actively recording.
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(liveColor.opacity(breathe ? 0.55 : 0.22), lineWidth: 1.5)
                .allowsHitTesting(false)
        )
        // Camera "咔嚓" flash.
        .overlay(
            Capsule(style: .continuous)
                .fill(.white)
                .opacity(shutterFlash ? 0.8 : 0)
                .allowsHitTesting(false)
        )
        .animation(Theme.morph, value: minimized)
        .animation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true), value: breathe)
        .onAppear { breathe = true }
        .onChange(of: model.shotToken) { _, _ in fireShutter() }
    }

    /// Snap the pill white, then fade it back — the camera "咔嚓".
    private func fireShutter() {
        shutterFlash = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            withAnimation(.easeOut(duration: 0.32)) { shutterFlash = false }
        }
    }

    private var shownElapsed: TimeInterval { model.elapsed }

    /// Glyph fallback for the recording-source indicator.
    private var sourceGlyph: String {
        switch model.sourceKind {
        case .display: return "display"
        case .region: return "crop"
        case .window, .application: return "macwindow"
        }
    }

    /// Full-colour app icon when a window/app is being recorded.
    private var sourceIcon: NSImage? {
        switch model.sourceKind {
        case .display, .region: return nil
        case .application: return appIcon(for: model.selectedAppBundleID)
        case .window:
            let bundle = model.windows.first(where: { $0.id == model.selectedWindowID })?.bundleID
            return appIcon(for: bundle)
        }
    }

    private var recIndicator: some View {
        HStack(spacing: 7) {
            PulsingDot(color: liveColor, pulsing: !paused, size: 10)
            // The REC/PAUSED word only shows when expanded — when compact the
            // pulsing dot alone carries the live signal, keeping the bar tight.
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

    /// Amber warning when the output volume is running low (the engine auto-stops
    /// if it keeps dropping). Shows the remaining space in its tooltip.
    private func lowDiskBadge(_ bytes: Int64) -> some View {
        Image(systemName: "externaldrive.fill.badge.exclamationmark")
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.orange)
            .padding(.horizontal, 5)
            .help("磁盘空间不足：剩余 \(bytes / 1_000_000) MB，即将自动停止")
    }

    private var controls: some View {
        HStack(spacing: 1) {
            CircleControl(systemName: paused ? "play.fill" : "pause.fill", iconSize: 15) {
                model.togglePause()
            }
            CircleControl(systemName: model.micEnabled ? "mic.fill" : "mic.slash.fill") {
                model.toggleMic()
            }
            if !minimized {
                ScreenshotButton(thumbnail: model.shotThumbnail) { model.screenshot() }
                CircleControl(systemName: "pencil.tip", active: model.annotating) {
                    model.toggleAnnotate()
                }
            }
            CircleControl(systemName: minimized ? "arrow.up.left.and.arrow.down.right" : "minus", iconSize: 15) {
                minimized.toggle()
            }
            CircleControl(systemName: "stop.fill", iconSize: 12, stop: true) {
                model.toggleRecording()
            }
        }
        .padding(.leading, 2)
    }
}

// MARK: - Screenshot button

/// The camera control that, right after a capture, shows the screenshot's
/// thumbnail popping *into* the icon — it springs in from a larger scale and
/// settles onto the button, reading as "the shot landed here".
private struct ScreenshotButton: View {
    let thumbnail: NSImage?
    let action: () -> Void

    var body: some View {
        CircleControl(systemName: "camera.fill", action: action)
            .overlay {
                if let thumbnail {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 22, height: 22)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(.white, lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                        .transition(.scale(scale: 2.2).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
            .animation(.spring(response: 0.34, dampingFraction: 0.62), value: thumbnail != nil)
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
            Text("已保存").font(.system(size: 13)).foregroundStyle(Theme.inkDim)
            Text(model.lastOutput?.lastPathComponent ?? "recording.mp4")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)

            Button("打开文件") {
                if let url = model.lastOutput { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
            .buttonStyle(.plain)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14).frame(height: 30)
            .background(Capsule().fill(Theme.blue))

            Button("完成") { model.justFinished = false }
                .buttonStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(Theme.inkDim)
                .padding(.horizontal, 12).frame(height: 30)
                .background(Capsule().fill(Color.black.opacity(0.06)))
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
        .pillGlass()
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Theme.green.opacity(0.38), lineWidth: 1)
        )
    }
}
