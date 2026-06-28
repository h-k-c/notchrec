import AppKit
import RecorderEngine
import SwiftUI

struct RowWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

// MARK: - Setup bar

struct SetupBar: View {
    @ObservedObject var model: RecorderViewModel
    @Binding var collapsed: Bool
    @State private var recordPressed = false
    @State private var expandedWidth: CGFloat = 520

    private enum Layout {
        static let collapsedWidth: CGFloat = 46
        static let pillHeight: CGFloat = 46
        static let collapseButtonWidth: CGFloat = 28
        static let collapseButtonHeight: CGFloat = 34
    }

    private var collapsedScale: CGFloat { Layout.collapsedWidth / max(expandedWidth, 1) }

    var body: some View {
        ZStack {
            expandedRow
                .fixedSize()
                .background(GeometryReader { g in
                    Color.clear.preference(key: RowWidthKey.self, value: g.size.width)
                })
                .scaleEffect(collapsed ? collapsedScale : 1, anchor: .center)
                .opacity(collapsed ? 0 : 1)
                .allowsHitTesting(!collapsed)
            expandOrb
                .opacity(collapsed ? 1 : 0)
                .allowsHitTesting(collapsed)
        }
        .frame(width: collapsed ? Layout.collapsedWidth : expandedWidth, height: Layout.pillHeight)
        .animation(Theme.morph, value: collapsed)
        .onPreferenceChange(RowWidthKey.self) { w in if w > 1 { expandedWidth = w } }
        .pillGlass()
    }

    private var expandedRow: some View {
        HStack(spacing: 3) {
            collapseButton
            PillDivider()
            screenMenu
            regionMenu
            WindowAppMenu(model: model)
            PillDivider()
            cameraMenu
            micMenu
            audioMenu
            PillDivider()
            gearMenu
            RecordButton(model: model)
        }
        .padding(.horizontal, 12)
    }

    private var expandOrb: some View {
        ApertureOrb(diameter: Layout.collapsedWidth)
            .contentShape(Circle())
            .onTapGesture { collapsed = false }
            .help("展开 VideoLoom")
    }

    private var collapseButton: some View {
        Button { collapsed = true } label: {
            Image(systemName: "arrow.down.right.and.arrow.up.left")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: Layout.collapseButtonWidth, height: Layout.collapseButtonHeight)
                .foregroundStyle(Theme.inkDim)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("收起为小球")
    }

    // MARK: - Capture Modes

    private var screenMenu: some View {
        IconMenu(disabled: model.displays.isEmpty) {
            SourceIcon(systemName: "display",
                       detailGlyph: model.sourceKind == .display ? deviceGlyph(selectedDisplayName, fallback: "display") : nil,
                       accent: Theme.blue,
                       isActive: model.sourceKind == .display,
                       restAccent: true)
        } menu: {
            ForEach(model.displays) { d in
                Button {
                    model.sourceKind = .display
                    model.selectedDisplayID = d.id
                } label: { iconRow("\(d.name) · \(d.width)×\(d.height)",
                                   on: model.sourceKind == .display && model.selectedDisplayID == d.id,
                                   glyph: deviceGlyph(d.name, fallback: "display")) }
            }
        }
        .help("屏幕：\(selectedDisplayName ?? "Built-in")")
    }

    private var regionMenu: some View {
        Button {
            model.selectRegion()
        } label: {
            SourceIcon(systemName: "crop",
                       detailGlyph: model.sourceKind == .region ? "viewfinder" : nil,
                       accent: Theme.cyan,
                       isActive: model.sourceKind == .region,
                       restAccent: true)
        }
        .buttonStyle(.plain)
        .disabled(model.displays.isEmpty)
        .help(model.sourceKind == .region ? "区域录制（点按重新框选）" : "框选录制区域")
    }

    // MARK: - Device Pickers

    private var cameraMenu: some View {
        IconMenu(disabled: model.cameras.isEmpty) {
            SourceIcon(systemName: model.cameraEnabled ? "video.fill" : "video.slash.fill",
                       detailGlyph: model.cameraEnabled ? deviceGlyph(selectedCameraName, fallback: "camera.fill") : nil,
                       accent: Theme.cyan,
                       isActive: model.cameraEnabled)
        } menu: {
            Button { model.cameraEnabled = false } label: { iconRow("关闭摄像头", on: !model.cameraEnabled, glyph: "video.slash.fill") }
            ForEach(model.cameras) { c in
                Button {
                    model.selectedCameraID = c.id
                    model.cameraEnabled = true
                } label: { iconRow(c.name,
                                   on: model.cameraEnabled && model.selectedCameraID == c.id,
                                   glyph: deviceGlyph(c.name, fallback: "camera.fill")) }
            }
        }
        .help("摄像头：\(model.cameraEnabled ? (selectedCameraName ?? "默认") : "关闭")")
    }

    private var micMenu: some View {
        IconMenu(disabled: model.microphones.isEmpty) {
            SourceIcon(systemName: model.micEnabled ? "mic.fill" : "mic.slash.fill",
                       detailGlyph: model.micEnabled ? deviceGlyph(selectedMicName, fallback: "mic.fill") : nil,
                       accent: Theme.green,
                       isActive: model.micEnabled)
        } menu: {
            Button { model.micEnabled = false } label: { iconRow("关闭麦克风", on: !model.micEnabled, glyph: "mic.slash.fill") }
            ForEach(model.microphones) { m in
                Button {
                    model.selectedMicID = m.id
                    model.micEnabled = true
                } label: { iconRow(m.name,
                                   on: model.micEnabled && model.selectedMicID == m.id,
                                   glyph: deviceGlyph(m.name, fallback: "mic.fill")) }
            }
        }
        .help("麦克风：\(model.micEnabled ? (selectedMicName ?? "默认") : "关闭")")
    }

    private var audioMenu: some View {
        IconMenu(disabled: false) {
            SourceIcon(systemName: model.systemAudioEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill",
                       detailGlyph: model.systemAudioEnabled ? "waveform" : nil,
                       accent: Theme.orange,
                       isActive: model.systemAudioEnabled)
        } menu: {
            Button { model.systemAudioEnabled = true } label: { iconRow("系统音频", on: model.systemAudioEnabled, glyph: "speaker.wave.2.fill") }
            Button { model.systemAudioEnabled = false } label: { iconRow("关闭音频", on: !model.systemAudioEnabled, glyph: "speaker.slash.fill") }
        }
        .help("音频：\(model.systemAudioEnabled ? "系统音频" : "关闭")")
    }

    private var gearMenu: some View {
        Menu {
            Button("设置…") { openSettings() }
            Divider()
            Button("退出 VideoLoom") { NSApplication.shared.terminate(nil) }
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 34, height: 34)
                .foregroundStyle(Theme.inkDim)
                .contentShape(Rectangle())
        }
        .modifier(BareMenu(disabled: false))
        .help("更多选项")
    }

    // MARK: - Helpers

    @ViewBuilder
    private func iconRow(_ text: String, on: Bool, appImage: NSImage? = nil, glyph: String? = nil) -> some View {
        Label {
            if on { Text("\(text)  ") + Text(Image(systemName: "checkmark")) }
            else { Text(text) }
        } icon: {
            if let appImage { Image(nsImage: appImage).renderingMode(.original) }
            else if let glyph { Image(systemName: glyph) }
        }
    }

    private func menuIcon(_ bundleID: String?) -> NSImage? {
        guard let img = appIcon(for: bundleID) else { return nil }
        let copy = img.copy() as! NSImage
        copy.size = NSSize(width: 16, height: 16)
        copy.isTemplate = false
        return copy
    }

    private func windowLabel(_ w: WindowInfo) -> String {
        let title = w.title.isEmpty ? "Untitled" : w.title
        return w.appName.isEmpty ? title : "\(w.appName) · \(title)"
    }

    private func deviceGlyph(_ name: String?, fallback: String) -> String {
        guard let n = name?.lowercased() else { return fallback }
        if n.contains("airpods") { return "airpods" }
        if n.contains("beats") { return "beats.headphones" }
        if n.contains("headphone") || n.contains("耳机") { return "headphones" }
        if n.contains("macbook") || n.contains("built-in") || n.contains("内建") || n.contains("内置") { return "laptopcomputer" }
        if n.contains("studio display") || n.contains("pro display") { return "display" }
        if n.contains("display") || n.contains("显示器") || n.contains("monitor") { return "display" }
        if n.contains("iphone") { return "iphone" }
        if n.contains("ipad") { return "ipad" }
        if n.contains("usb") { return "cable.connector" }
        return fallback
    }

    private var selectedDisplayName: String? {
        model.displays.first(where: { $0.id == model.selectedDisplayID })?.name
    }
    private var selectedCameraName: String? {
        model.cameras.first(where: { $0.id == model.selectedCameraID })?.name
    }
    private var selectedMicName: String? {
        model.microphones.first(where: { $0.id == model.selectedMicID })?.name
    }
}

// MARK: - Window / App menu (extracted)

private struct WindowAppMenu: View {
    @ObservedObject var model: RecorderViewModel

    var body: some View {
        IconMenu(disabled: false) {
            SourceIcon(systemName: "macwindow.on.rectangle",
                       appIcon: currentIcon,
                       accent: Theme.purple,
                       isActive: isActive,
                       restAccent: true)
        } menu: {
            Section("应用") {
                if model.applications.isEmpty { Text("无应用") }
                ForEach(model.applications) { a in
                    Button {
                        model.sourceKind = .application
                        model.selectedAppBundleID = a.id
                    } label: { menuRow("\(a.name) (\(a.windowCount))",
                                       on: model.sourceKind == .application && model.selectedAppBundleID == a.id,
                                       appImage: scaledIcon(a.id)) }
                }
            }
            Section("窗口") {
                if model.windows.isEmpty { Text("无窗口") }
                ForEach(model.windows) { w in
                    Button {
                        model.sourceKind = .window
                        model.selectedWindowID = w.id
                    } label: { menuRow(windowLabel(w),
                                       on: model.sourceKind == .window && model.selectedWindowID == w.id,
                                       appImage: scaledIcon(w.bundleID)) }
                }
            }
        }
        .help("窗口 / 应用：\(displayName ?? "未选择")")
    }

    private var isActive: Bool {
        model.sourceKind == .window || model.sourceKind == .application
    }

    private var currentIcon: NSImage? {
        switch model.sourceKind {
        case .application: return appIcon(for: model.selectedAppBundleID)
        case .window:
            let bundle = model.windows.first(where: { $0.id == model.selectedWindowID })?.bundleID
            return appIcon(for: bundle)
        default: return nil
        }
    }

    private var displayName: String? {
        switch model.sourceKind {
        case .application: return model.applications.first(where: { $0.id == model.selectedAppBundleID })?.name
        case .window:
            guard let w = model.windows.first(where: { $0.id == model.selectedWindowID }) else { return nil }
            return w.appName.isEmpty ? w.title : w.appName
        default: return nil
        }
    }

    private func scaledIcon(_ bundleID: String?) -> NSImage? {
        guard let img = appIcon(for: bundleID) else { return nil }
        let copy = img.copy() as! NSImage
        copy.size = NSSize(width: 16, height: 16)
        copy.isTemplate = false
        return copy
    }

    private func windowLabel(_ w: WindowInfo) -> String {
        let title = w.title.isEmpty ? "Untitled" : w.title
        return w.appName.isEmpty ? title : "\(w.appName) · \(title)"
    }

    @ViewBuilder
    private func menuRow(_ text: String, on: Bool, appImage: NSImage? = nil) -> some View {
        Label {
            if on { Text("\(text)  ") + Text(Image(systemName: "checkmark")) }
            else { Text(text) }
        } icon: {
            if let appImage { Image(nsImage: appImage).renderingMode(.original) }
        }
    }
}

// MARK: - Record button (extracted)

private struct RecordButton: View {
    @ObservedObject var model: RecorderViewModel
    @State private var pressed = false

    private enum Layout {
        static let diameter: CGFloat = 38
        static let iconSize: CGFloat = 15
        static let hPadding: CGFloat = 4
        static let pressedScale: CGFloat = 0.85
    }

    private var isBusy: Bool {
        if case .preparing = model.state { return true }
        if case .stopping = model.state { return true }
        return false
    }

    var body: some View {
        Button {
            pressed = true
            model.toggleRecording()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { pressed = false }
        } label: {
            Circle()
                .fill(LinearGradient(colors: [Theme.blueLt, Theme.blue],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: Layout.diameter, height: Layout.diameter)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.30), lineWidth: 1))
                .overlay(
                    Image(systemName: "video.fill")
                        .font(.system(size: Layout.iconSize, weight: .bold))
                        .foregroundStyle(.white)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Layout.hPadding)
        .scaleEffect(pressed ? Layout.pressedScale : 1)
        .animation(Theme.spring, value: pressed)
        .disabled(isBusy)
        .opacity(isBusy ? 0.5 : 1)
        .help("开始录制")
    }
}
