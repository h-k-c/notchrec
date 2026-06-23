import AppKit
import RecorderEngine
import SwiftUI

/// Reports the expanded setup row's natural width up to `SetupBar`.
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
    /// Measured natural width of the expanded row, so the collapse animates
    /// between two *definite* widths (`46 ↔ measured`). Kept **concrete** (not
    /// optional) and seeded with the panel's launch width: a `nil` frame width
    /// doesn't interpolate — the first collapse/expand snapped, cutting both ends
    /// off in one jump — so there must always be a real number to animate from.
    @State private var expandedWidth: CGFloat = 520

    // Collapse is one synchronised "shrink into the orb" morph, all on the shared
    // `Theme.morph` spring so it reads as a single motion (not a pile of mismatched
    // timings). The row is scaled by *exactly* the ratio the capsule width shrinks
    // (`46 / expandedWidth`) about the centre, so the rendered row is always the
    // same width as the capsule — it can never overflow and get clipped. The orb
    // just cross-fades (no scaling of its own) to keep the number of moving parts
    // down, so the transition looks calm instead of busy.

    /// Scale that makes the full-width row exactly fill the 46pt collapsed capsule.
    private var collapsedScale: CGFloat { 46 / max(expandedWidth, 1) }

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
        .frame(width: collapsed ? 46 : expandedWidth, height: 46)
        .animation(Theme.morph, value: collapsed)
        .onPreferenceChange(RowWidthKey.self) { w in if w > 1 { expandedWidth = w } }
        .pillGlass()
    }

    private var expandedRow: some View {
        HStack(spacing: 3) {
            collapseButton

            PillDivider()

            // Capture modes — screen, region, and a merged window/app selector.
            screenMenu
            regionMenu
            windowAppMenu

            PillDivider()

            // Device pickers.
            cameraMenu
            micMenu
            audioMenu

            PillDivider()

            gearMenu
            recordButton
        }
        .padding(.horizontal, 12)
    }

    /// Collapsed state: a round glyph. A *tap* expands it; a *drag* (handled by
    /// the pill-wide `DragGesture` in `ControlPanelView`, which only engages past
    /// a movement threshold) moves the window without firing this tap. Using a
    /// plain `onTapGesture` — not a Button — keeps that distinction clean.
    private var expandOrb: some View {
        ApertureOrb(diameter: 46)
            .contentShape(Circle())
            .onTapGesture { toggle(false) }
            .help("展开 VideoLoom")
    }

    private var collapseButton: some View {
        Button { toggle(true) } label: {
            Image(systemName: "arrow.down.right.and.arrow.up.left")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 28, height: 34)
                .foregroundStyle(Theme.inkDim)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("收起为小球")
    }

    /// Just flip the state — the staggered `.animation(value:)` modifiers in
    /// `body` own the motion (a `withAnimation` here would override their offset
    /// timelines and bring the clipping back).
    private func toggle(_ value: Bool) {
        collapsed = value
    }

    // Capture modes ---------------------------------------------------------

    private var screenMenu: some View {
        IconMenu(disabled: model.displays.isEmpty) {
            SourceIcon(systemName: "display",
                       detailGlyph: model.sourceKind == .display ? deviceGlyph(selectedDisplayName, fallback: "display") : nil,
                       accent: Theme.blue,
                       isActive: model.sourceKind == .display)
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

    /// Region capture, broken out as its own control (separate from whole-screen
    /// display capture). Picking "选择区域…" drops the drag selector; once a region
    /// is set the menu shows its size and lets you re-select or clear it.
    private var regionMenu: some View {
        IconMenu(disabled: model.displays.isEmpty) {
            SourceIcon(systemName: "crop",
                       detailGlyph: model.sourceKind == .region ? "viewfinder" : nil,
                       accent: Theme.cyan,
                       isActive: model.sourceKind == .region)
        } menu: {
            Button {
                model.selectRegion()
            } label: { iconRow(model.selectedRegion == nil ? "选择区域…" : "重新选择…",
                               on: false, glyph: "crop") }
            if let r = model.selectedRegion {
                Button {
                    model.sourceKind = .region
                } label: { iconRow("区域：\(Int(r.width))×\(Int(r.height))",
                                   on: model.sourceKind == .region, glyph: "viewfinder") }
                Divider()
                Button { model.clearRegion() } label: { iconRow("清除区域", on: false, glyph: "xmark") }
            }
        }
        .help(model.sourceKind == .region ? "区域录制" : "选择录制区域")
    }

    /// Window and application capture merged into one selector. Once a target is
    /// chosen the button shows that app's real, full-colour icon.
    private var windowAppMenu: some View {
        IconMenu(disabled: false) {
            SourceIcon(systemName: "macwindow.on.rectangle",
                       appIcon: windowAppIcon,
                       accent: Theme.purple,
                       isActive: isWindowApp)
        } menu: {
            Section("应用") {
                if model.applications.isEmpty { Text("无应用") }
                ForEach(model.applications) { a in
                    Button {
                        model.sourceKind = .application
                        model.selectedAppBundleID = a.id
                    } label: { iconRow("\(a.name) (\(a.windowCount))",
                                       on: model.sourceKind == .application && model.selectedAppBundleID == a.id,
                                       appImage: menuIcon(a.id)) }
                }
            }
            Section("窗口") {
                if model.windows.isEmpty { Text("无窗口") }
                ForEach(model.windows) { w in
                    Button {
                        model.sourceKind = .window
                        model.selectedWindowID = w.id
                    } label: { iconRow(windowLabel(w),
                                       on: model.sourceKind == .window && model.selectedWindowID == w.id,
                                       appImage: menuIcon(w.bundleID)) }
                }
            }
        }
        .help("窗口 / 应用：\(windowAppName ?? "未选择")")
    }

    private var isWindowApp: Bool {
        model.sourceKind == .window || model.sourceKind == .application
    }

    /// The full-colour app icon for the current window/app selection, if any.
    private var windowAppIcon: NSImage? {
        switch model.sourceKind {
        case .application: return appIcon(for: model.selectedAppBundleID)
        case .window:
            let bundle = model.windows.first(where: { $0.id == model.selectedWindowID })?.bundleID
            return appIcon(for: bundle)
        default: return nil
        }
    }

    private var windowAppName: String? {
        switch model.sourceKind {
        case .application: return selectedAppName
        case .window: return selectedWindowName
        default: return nil
        }
    }

    // Device pickers --------------------------------------------------------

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

    // Record ----------------------------------------------------------------

    private var recordButton: some View {
        Button {
            recordPressed = true
            model.toggleRecording()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { recordPressed = false }
        } label: {
            Circle()
                .fill(LinearGradient(colors: [Theme.blueLt, Theme.blue],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 38, height: 38)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.30), lineWidth: 1))
                .overlay(
                    Image(systemName: "video.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
        .scaleEffect(recordPressed ? 0.85 : 1)
        .animation(Theme.spring, value: recordPressed)
        .disabled(isBusy)
        .opacity(isBusy ? 0.5 : 1)
        .help("开始录制")
    }

    private var isBusy: Bool {
        if case .preparing = model.state { return true }
        if case .stopping = model.state { return true }
        return false
    }

    // Helpers ---------------------------------------------------------------

    /// A menu row with a leading icon — a full-colour app icon or a device-type
    /// glyph — and a trailing checkmark when it's the current selection. (A macOS
    /// menu item has a single image slot, so the checkmark rides in the title.)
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

    /// App icon resolved from a bundle id and sized for a menu row, kept full
    /// colour (non-template) so the menu doesn't tint it to the text colour.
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

    /// A small SF Symbol that hints at the *type* of the selected device — built-in
    /// vs external display, AirPods/headphones, etc. — falling back to the
    /// picker's category glyph when the name isn't recognised.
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
    private var selectedWindowName: String? {
        guard let w = model.windows.first(where: { $0.id == model.selectedWindowID }) else { return nil }
        return w.appName.isEmpty ? w.title : w.appName
    }
    private var selectedAppName: String? {
        model.applications.first(where: { $0.id == model.selectedAppBundleID })?.name
    }
    private var selectedCameraName: String? {
        model.cameras.first(where: { $0.id == model.selectedCameraID })?.name
    }
    private var selectedMicName: String? {
        model.microphones.first(where: { $0.id == model.selectedMicID })?.name
    }
}
