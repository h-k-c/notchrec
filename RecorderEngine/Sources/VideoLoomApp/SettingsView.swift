import AppKit
import RecorderEngine
import SwiftUI

/// Low-frequency preferences as one seamless sheet of light, high-transparency
/// glass — the desktop shows through, brighter cards float on top, text is dark
/// for contrast. Edits `model.settings` and persists on change.
struct SettingsView: View {
    @ObservedObject var model: RecorderViewModel

    var body: some View {
        // No ScrollView — the window sizes to the content's height so everything
        // fits without scrolling.
        VStack(alignment: .leading, spacing: 14) {
            header
            outputCard
            videoCard
            bubbleCard
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 18)
        .padding(.top, 10)            // just clear the traffic lights — no big empty band
        .frame(width: 380)
        .background(
            ZStack {
                SettingsGlass()
                Color.white.opacity(0.10)   // lift the frost lighter, Control-Center style
            }
            .ignoresSafeArea()
        )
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
            Text("VideoLoom").font(.system(size: 16, weight: .bold))
            Spacer()
        }
        .padding(.horizontal, 2)
    }

    // MARK: - Output

    private var outputCard: some View {
        SettingsCard(title: "保存位置", color: Theme.screen) {
            VStack(alignment: .leading, spacing: 8) {
                Text("录制文件保存到")
                    .font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    // The current folder, in a recessed glass field.
                    HStack(spacing: 7) {
                        Image(systemName: "folder.fill")
                            .font(.system(size: 11)).foregroundStyle(Theme.screen)
                        Text(model.settings.outputDirectory.path)
                            .font(.caption).lineLimit(1).truncationMode(.middle)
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

                    Button("选择…", action: chooseFolder)
                        .buttonStyle(GlassButtonStyle(accent: Theme.screen))
                }
            }
        }
    }

    // MARK: - Video

    private var videoCard: some View {
        SettingsCard(title: "视频", color: Theme.video) {
            VStack(alignment: .leading, spacing: 12) {
                settingRow("编码") {
                    GlassSegmented(options: [("H.264", false), ("HEVC", true)],
                                   selection: $model.settings.codecIsHEVC, accent: Theme.video)
                }
                settingRow("分辨率") {
                    GlassSegmented(options: [("原始", 1.0), ("75%", 0.75), ("50%", 0.5)],
                                   selection: $model.settings.scale, accent: Theme.video)
                }
                settingRow("帧率") {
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
        SettingsCard(title: "摄像头浮窗", color: Theme.audio) {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("大小").font(.system(size: 13, weight: .medium))
                        Spacer()
                        Text("\(Int(model.settings.bubbleDiameterRatio * 100))%")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Slider(value: $model.settings.bubbleDiameterRatio, in: 0.10...0.30)
                        .tint(Theme.audio)
                }
                Text("录制时可将摄像头浮窗拖到屏幕任意位置。")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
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

// MARK: - Glass button

/// A small frosted capsule button matching the cards — accent text on thin
/// material with an accent rim, pressing scales it slightly.
private struct GlassButtonStyle: ButtonStyle {
    var accent: Color = Theme.blue

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(accent)
            .padding(.horizontal, 14)
            .frame(height: 30)
            .background(Capsule(style: .continuous).fill(.ultraThinMaterial))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.6), accent.opacity(0.35)],
                                       startPoint: .top, endPoint: .bottom),
                        lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.10), radius: 4, y: 2)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// MARK: - Glass segmented control

/// A capsule segmented control matching the pill: a faint glass track with the
/// selected segment in its category accent.
private struct GlassSegmented<Value: Hashable>: View {
    let options: [(String, Value)]
    @Binding var selection: Value
    var accent: Color = Theme.blue

    var body: some View {
        HStack(spacing: 3) {
            ForEach(options.indices, id: \.self) { i in
                let (label, value) = options[i]
                let on = selection == value
                Text(label)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.primary.opacity(0.6)))
                    .frame(maxWidth: .infinity)
                    .frame(height: 26)
                    .background(
                        Capsule(style: .continuous)
                            .fill(on ? AnyShapeStyle(accent.gradient) : AnyShapeStyle(Color.clear))
                            .shadow(color: on ? accent.opacity(0.35) : .clear, radius: 4, y: 1)
                    )
                    .contentShape(Capsule())
                    .onTapGesture {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { selection = value }
                    }
            }
        }
        .padding(3)
        .background(Capsule(style: .continuous).fill(.ultraThinMaterial))
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.1)],
                                             startPoint: .top, endPoint: .bottom), lineWidth: 1)
        )
    }
}

// MARK: - Card

/// Brighter frosted card floating on the window glass: a thin material fill, a
/// soft accent-tinted highlight border and a category-coloured header.
private struct SettingsCard<Content: View>: View {
    let title: String
    let color: Color
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.caption2).fontWeight(.semibold)
                .foregroundStyle(color).tracking(0.6)
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(   // top sheen, brighter at the top edge like a glass tile
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(LinearGradient(colors: [.white.opacity(0.30), .white.opacity(0.04)],
                                             startPoint: .top, endPoint: .bottom))
                )
        )
        .overlay(   // bright glass rim — top-left highlight fading to a faint edge
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.15), .white.opacity(0.05)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.12), radius: 12, x: 0, y: 5)
    }
}

// MARK: - Window glass + chrome

/// Full-bleed light vibrancy behind the content (extends under the title bar via
/// `ignoresSafeArea`), so the desktop blurs through bright and clear.
private struct SettingsGlass: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .underWindowBackground
        v.blendingMode = .behindWindow
        v.state = .active
        v.isEmphasized = true
        v.appearance = NSAppearance(named: .aqua)   // light glass
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// Turns the host `NSWindow` into transparent, title-less chrome so the glass
/// reads as one piece — no separate title-bar block.
private struct WindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async { [weak v] in
            guard let w = v?.window else { return }
            w.isOpaque = false
            w.backgroundColor = .clear
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.titlebarSeparatorStyle = .none
            w.styleMask.insert(.fullSizeContentView)
            w.isMovableByWindowBackground = true
            w.appearance = NSAppearance(named: .aqua)
        }
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
