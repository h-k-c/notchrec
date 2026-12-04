import AppKit
import RecorderEngine
import SwiftUI

/// Low-frequency preferences as one seamless sheet of light, high-transparency
/// glass — the desktop shows through, brighter cards float on top, text is dark
/// for contrast. Edits `model.settings` and persists on change.
struct SettingsView: View {
    @ObservedObject var model: RecorderViewModel
    @ObservedObject private var lang = LanguageManager.shared

    /// Measured height of the settings content, so the window can grow and
    /// shrink with it (switching display mode adds/removes rows).
    @State private var contentHeight: CGFloat = 0

    /// Plain opaque window by default: the vibrancy backdrop costs a
    /// WindowServer pass per frame (and feels like a 30 Hz window), and its
    /// translucency is a constant source of visual bugs. Opt back in with
    /// `NOTCHREC_GLASS_UI=1`.
    static var plainStyle: Bool {
        ProcessInfo.processInfo.environment["NOTCHREC_GLASS_UI"] == nil
    }

    /// Content taller than this scrolls instead of overflowing the screen.
    private var maxHeight: CGFloat {
        let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame.height ?? 900
        return max(320, visible - 80)
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 14) {
                header
                outputCard
                videoCard
                bubbleCard
                generalCard
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 18)
            .padding(.top, 10)        // just clear the traffic lights — no big empty band
            .frame(width: 380)
            .background(
                GeometryReader { proxy in
                    Color.clear.preference(key: SettingsContentHeightKey.self,
                                           value: proxy.size.height)
                }
            )
        }
        .scrollIndicators(contentHeight > maxHeight ? .automatic : .never)
        .frame(width: 380)
        .frame(height: min(max(contentHeight, 220), maxHeight))
        .onPreferenceChange(SettingsContentHeightKey.self) { contentHeight = $0 }
        .background {
            if Self.plainStyle {
                Color(nsColor: .windowBackgroundColor)
            } else {
                SettingsGlass()
            }
        }
        .background(WindowConfigurator())
        .tint(Theme.blue)
        .preferredColorScheme(.light)
        .onChange(of: model.settings) { _, newValue in newValue.save() }
    }

    // MARK: - Header

    /// Branded title filling the top strip (the OS title is hidden for the
    /// one-piece glass look).
    private var header: some View {
        HStack(spacing: 9) {
            Image(systemName: "video.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(LinearGradient(colors: [Theme.blueLt, Theme.blue],
                                                         startPoint: .top, endPoint: .bottom)))
            Text("NotchRec").font(.system(size: 16, weight: .bold))
            Spacer()
        }
        .padding(.horizontal, 2)
        .contentShape(Rectangle())
        .gesture(
            DragGesture()
                .onChanged { _ in
                    NSApp.keyWindow?.performDrag(with: NSApp.currentEvent ?? NSEvent())
                }
        )
    }

    // MARK: - Output

    private var outputCard: some View {
        SettingsCard(title: L.settingsSaveLocation, color: Theme.screen) {
            VStack(alignment: .leading, spacing: 8) {
                Text(L.settingsSaveTo)
                    .font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    // The current folder, in a recessed glass field.
                    HStack(spacing: 7) {
                        Image(systemName: "folder.fill")
                            .font(.system(size: 11)).foregroundStyle(Theme.screen)
                        Text(model.settings.outputDirectory.path)
                            .font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(.black.opacity(0.05))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(.white.opacity(0.45), lineWidth: 1)
                    )

                    Button(L.settingsChoose, action: chooseFolder)
                        .buttonStyle(GlassButtonStyle(accent: Theme.screen))
                }
            }
        }
    }

    // MARK: - Video

    private var videoCard: some View {
        SettingsCard(title: L.settingsVideo, color: Theme.video) {
            VStack(alignment: .leading, spacing: 12) {
                settingRow(L.settingsCodec) {
                    GlassSegmented(options: [("H.264", false), ("HEVC", true)],
                                   selection: $model.settings.codecIsHEVC, accent: Theme.video)
                }
                settingRow(L.settingsQuality) {
                    GlassSegmented(
                        options: [(L.settingsQualityEconomy, VideoQuality.economy), (L.settingsQualityBalanced, .balanced), (L.settingsQualityHigh, .high)],
                        selection: $model.settings.quality, accent: Theme.video)
                }
                settingRow(L.settingsResolution) {
                    GlassSegmented(options: [(L.settingsResolutionOriginal, 1.0), ("75%", 0.75), ("50%", 0.5)],
                                   selection: $model.settings.scale, accent: Theme.video)
                }
                settingRow(L.settingsFrameRate) {
                    HStack(spacing: 8) {
                        Spacer()
                        Text("\(model.settings.fps) fps")
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                        Stepper("", value: $model.settings.fps, in: 10...60, step: 5).labelsHidden()
                    }
                }
            }
        }
    }

    // MARK: - Camera bubble

    private var bubbleCard: some View {
        SettingsCard(title: L.settingsCameraOverlay, color: Theme.audio) {
            VStack(alignment: .leading, spacing: 8) {
                settingRow(L.settingsStyle) {
                    GlassSegmented(
                        options: [(L.settingsBubble, CameraStyle.bubble), (L.settingsRect, .rect), (L.settingsCutout, .cutout)],
                        selection: $model.settings.cameraStyle, accent: Theme.audio)
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(L.settingsSize).font(.system(size: 13, weight: .medium))
                        Spacer()
                        Text("\(Int(model.settings.bubbleDiameterRatio * 100))%")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Slider(value: $model.settings.bubbleDiameterRatio, in: 0.10...0.30)
                        .tint(Theme.audio)
                }
                Text(L.settingsCameraOverlayHint)
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - General

    private var generalCard: some View {
        SettingsCard(title: L.settingsRecording, color: Theme.screen) {
            VStack(alignment: .leading, spacing: 12) {
                settingRow(L.settingsDisplayMode) {
                    GlassSegmented(
                        options: [(L.settingsDynamicIsland, IslandDisplayMode.notch), (L.settingsPill, .pill)],
                        selection: $model.settings.islandDisplayMode, accent: Theme.screen)
                }
                if model.settings.islandDisplayMode == .notch, hasExternalScreen {
                    settingRow(L.settingsShowOn) {
                        GlassSegmented(
                            options: [(L.settingsBuiltin, IslandScreenTarget.builtin), (L.settingsExternal, .external)],
                            selection: $model.settings.islandScreenTarget, accent: Theme.screen)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
                settingRow(L.settingsCountdown) {
                    GlassSegmented(options: [(L.settingsOff, false), (L.settingsCountdown321, true)],
                                   selection: $model.settings.countdownEnabled, accent: Theme.screen)
                }
                settingRow(L.settingsExportAudio) {
                    GlassSegmented(options: [(L.settingsOff, false), (".m4a", true)],
                                   selection: $model.settings.exportAudioFile, accent: Theme.screen)
                }
                // Language picker
                settingRow(L.settingsLanguage) {
                    GlassSegmented(
                        options: LanguageManager.Language.allCases.map { ($0.displayName, $0) },
                        selection: $lang.currentLanguage, accent: Theme.screen)
                }
                Text(L.settingsGlobalShortcut)
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .animation(.easeInOut(duration: 0.2), value: model.settings.islandDisplayMode)
        }
    }

    /// Whether an external display is currently connected.
    private var hasExternalScreen: Bool {
        NSScreen.screens.contains { !$0.isBuiltin }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = model.settings.outputDirectory
        if panel.runModal() == .OK, let url = panel.url {
            model.settings.outputDirectory = url
        }
    }

    @ViewBuilder
    private func settingRow<C: View>(_ label: String, @ViewBuilder _ control: () -> C) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 84, alignment: .leading)
            control()
        }
    }
}


// MARK: - Content height plumbing

private struct SettingsContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
