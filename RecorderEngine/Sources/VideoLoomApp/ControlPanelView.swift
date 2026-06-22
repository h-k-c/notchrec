import AppKit
import RecorderEngine
import SwiftUI

/// The floating control pill, a 1:1 reproduction of the designer's widget
/// (`videoloom-widget.html`). It has two faces sharing one glass capsule:
///
///  • **Setup** — camera circle · screen/window/app modes · camera/mic/audio
///    device pickers · gear · the red record button.
///  • **Recording** — camera circle · REC indicator · timer · mic meter ·
///    pause/mic/shot/annotate/minimize/stop, collapsing to a "saved" bar when a
///    recording finishes.
///
/// Pause / screenshot / annotate are UI-only placeholders: the engine exposes
/// start/stop today, so pause freezes the *displayed* timer (the capture keeps
/// running) and shot/annotate are no-ops awaiting engine support.
struct ControlPanelView: View {
    @ObservedObject var model: RecorderViewModel
    /// Called on each drag step (the window reads the live mouse position itself,
    /// so no translation is passed) and once on release. Supplied by
    /// `IslandWindow`; the pill owns the drag so a release is never mistaken for a
    /// tap (the bug where moving the pill re-expanded it).
    var onDrag: () -> Void = {}
    var onDragEnd: () -> Void = {}
    /// Setup bar collapsed to a small orb to get out of the way. Expands on tap.
    @State private var collapsed = false

    var body: some View {
        Group {
            if model.justFinished {
                FinishedBar(model: model)
            } else if model.isRecording {
                RecordingBar(model: model)
            } else {
                SetupBar(model: model, collapsed: $collapsed)
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: model.isRecording)
        .animation(.easeOut(duration: 0.2), value: model.justFinished)
        // Drag the whole pill to move its window. `minimumDistance: 6` means a
        // stationary press still reaches the buttons/orb as a tap — only real
        // movement starts a drag — so dragging never fires a click. Runs
        // simultaneously so embedded controls keep working.
        .simultaneousGesture(
            DragGesture(minimumDistance: 6)
                .onChanged { _ in onDrag() }
                .onEnded { _ in onDragEnd() }
        )
        .task { await model.refreshSources() }
    }
}

/// Reports the expanded setup row's natural width up to `SetupBar`.
private struct RowWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

// MARK: - Setup bar

private struct SetupBar: View {
    @ObservedObject var model: RecorderViewModel
    @Binding var collapsed: Bool
    @State private var recordPressed = false
    /// Measured natural width of the expanded row, so the collapse animates
    /// between two *definite* widths (`46 ↔ measured`). Kept **concrete** (not
    /// optional) and seeded with the panel's launch width: a `nil` frame width
    /// doesn't interpolate — the first collapse/expand snapped, cutting both ends
    /// off in one jump — so there must always be a real number to animate from.
    @State private var expandedWidth: CGFloat = 520

    // Collapse is a single, fully-synchronised "shrink into the orb" morph. The
    // trick that kills the old both-ends clipping: the row is scaled by *exactly*
    // the same ratio the capsule width shrinks (`46 / expandedWidth`), about the
    // centre. So the rendered row is always the same width as the capsule — it can
    // never overflow and get chopped — and it visibly shrinks (with a fade) as the
    // pill closes, instead of just blinking out. One `.animation` drives width,
    // scale and opacity together so they stay locked in step (any offset between
    // them is what reintroduces the clip).
    /// Near-critically damped (no bounce). Intentionally a little *faster* than the
    /// window on collapse and *slower* on expand, so the content always stays
    /// inside the window's frame and never clips (see `IslandWindow.fit`).
    private var expandMorph: Animation { .spring(response: 0.46, dampingFraction: 1.0) }
    private var collapseMorph: Animation { .spring(response: 0.50, dampingFraction: 1.0) }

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
                .scaleEffect(collapsed ? 1 : 0.4, anchor: .center)
                .opacity(collapsed ? 1 : 0)
                .allowsHitTesting(collapsed)
        }
        .frame(width: collapsed ? 46 : expandedWidth, height: 46)
        .animation(collapsed ? collapseMorph : expandMorph, value: collapsed)
        .onPreferenceChange(RowWidthKey.self) { w in if w > 1 { expandedWidth = w } }
        .pillGlass()
    }

    private var expandedRow: some View {
        HStack(spacing: 3) {
            collapseButton

            PillDivider()

            // Capture modes — screen + a merged window/app selector.
            screenMenu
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

    @ViewBuilder private func check(_ text: String, on: Bool) -> some View {
        if on { Label(text, systemImage: "checkmark") } else { Text(text) }
    }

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

// MARK: - Recording bar

private struct RecordingBar: View {
    @ObservedObject var model: RecorderViewModel
    @State private var paused = false
    /// Recording starts in the compact form (just source · timer · pause · mic ·
    /// stop). The ↖↘ button expands it to reveal the REC meter and extra tools.
    @State private var minimized = true
    /// Displayed seconds — frozen while "paused" so the timer reads steady even
    /// though the underlying capture keeps running.
    @State private var frozenElapsed: TimeInterval = 0

    var body: some View {
        HStack(spacing: 2) {
            // What's being recorded — the source's app icon or a screen glyph.
            SourceIcon(systemName: sourceGlyph, appIcon: sourceIcon, accent: Theme.blue, isActive: true)

            if !minimized {
                PillDivider()
                recIndicator
                PillDivider()
            } else {
                Spacer().frame(width: 8)
            }

            Timecode(seconds: shownElapsed)

            if !minimized {
                PillDivider()
                MicMeter(active: model.micEnabled)
            }

            controls
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
        .pillGlass()
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: minimized)
    }

    private var shownElapsed: TimeInterval { paused ? frozenElapsed : model.elapsed }

    /// Glyph fallback for the recording-source indicator.
    private var sourceGlyph: String {
        model.sourceKind == .display ? "display" : "macwindow"
    }

    /// Full-colour app icon when a window/app is being recorded.
    private var sourceIcon: NSImage? {
        switch model.sourceKind {
        case .display: return nil
        case .application: return appIcon(for: model.selectedAppBundleID)
        case .window:
            let bundle = model.windows.first(where: { $0.id == model.selectedWindowID })?.bundleID
            return appIcon(for: bundle)
        }
    }

    private var recIndicator: some View {
        HStack(spacing: 6) {
            PulsingDot(color: paused ? Theme.orange : Theme.red, pulsing: !paused)
            Text(paused ? "PAUSED" : "REC")
                .font(.system(size: 11, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(paused ? Theme.orange : Theme.red)
        }
        .padding(.horizontal, 6)
    }

    private var controls: some View {
        HStack(spacing: 1) {
            CircleControl(systemName: paused ? "play.fill" : "pause.fill", iconSize: 15) {
                paused.toggle()
                if paused { frozenElapsed = model.elapsed }
            }
            CircleControl(systemName: model.micEnabled ? "mic.fill" : "mic.slash.fill") {
                model.toggleMic()
            }
            if !minimized {
                CircleControl(systemName: "camera.fill") { /* screenshot — pending engine support */ }
                CircleControl(systemName: "pencil.tip") { /* annotate — pending engine support */ }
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

// MARK: - Finished ("saved") bar

private struct FinishedBar: View {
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

// MARK: - Pieces

/// Breathing record dot (`@keyframes breathe`).
private struct PulsingDot: View {
    let color: Color
    let pulsing: Bool
    @State private var on = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 9, height: 9)
            .scaleEffect(pulsing && on ? 0.68 : 1)
            .opacity(pulsing && on ? 0.4 : 1)
            .animation(pulsing ? .easeInOut(duration: 0.95).repeatForever(autoreverses: true) : .default,
                       value: on)
            .onAppear { on = true }
    }
}

/// Monospaced HH:MM:SS timer.
private struct Timecode: View {
    let seconds: TimeInterval
    var compact: Bool = false

    var body: some View {
        let total = Int(seconds)
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        HStack(spacing: 0) {
            digits(h); sep(); digits(m); sep(); digits(s)
        }
        .font(.system(size: compact ? 14 : 19, weight: .medium, design: .monospaced))
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 6)
        .monospacedDigit()
        // The "jump" — digits roll over with an elastic spring as they change.
        .contentTransition(.numericText())
        .animation(.spring(response: 0.32, dampingFraction: 0.6), value: total)
    }

    private func digits(_ v: Int) -> some View {
        Text(String(format: "%02d", v))
    }
    private func sep() -> some View {
        Text(":").foregroundStyle(Color.black.opacity(0.3)).padding(.horizontal, 1)
    }
}

/// Animated mic level meter — four bars rising and falling while live.
private struct MicMeter: View {
    let active: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: active ? "mic.fill" : "mic.slash.fill")
                .font(.system(size: 14))
                .foregroundStyle(active ? Theme.green : Theme.red.opacity(0.7))
            TimelineView(.animation) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                HStack(alignment: .bottom, spacing: 2.5) {
                    ForEach(0..<4, id: \.self) { i in
                        let h = active
                            ? 4 + 11 * abs(sin(t * 3 + Double(i) * 0.9))
                            : 3
                        Capsule()
                            .fill(active ? Theme.green : Color.black.opacity(0.18))
                            .frame(width: 3, height: h)
                    }
                }
                .frame(height: 18, alignment: .bottom)
            }
        }
        .padding(.horizontal, 5)
    }
}

// MARK: - Menu chrome

/// A source/device picker whose rich `icon` — including its trailing detail
/// glyph or app icon — renders in full, with the pop-up `menu` overlaid invisibly
/// so the whole icon stays the click target.
///
/// macOS keeps only the *first* element of a `Menu`'s custom label, which dropped
/// every picker's trailing glyph when the `SourceIcon` was used as the label
/// directly. Making the icon the base view and overlaying a clear-labelled menu
/// sidesteps that entirely.
private struct IconMenu<Icon: View, MenuContent: View>: View {
    var disabled: Bool
    @ViewBuilder var icon: Icon
    @ViewBuilder var menu: MenuContent

    var body: some View {
        icon
            .overlay {
                Menu {
                    menu
                } label: {
                    Color.clear.contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .disabled(disabled)
            }
            .opacity(disabled ? 0.4 : 1)
    }
}

/// Shared chrome for the borderless, indicator-less pop-up menus.
private struct BareMenu: ViewModifier {
    let disabled: Bool
    func body(content: Content) -> some View {
        content
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .disabled(disabled)
            .opacity(disabled ? 0.4 : 1)
    }
}

// MARK: - Settings action

@MainActor
func openSettings() {
    NSApp.activate(ignoringOtherApps: true)
    if #available(macOS 14, *) {
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
    } else {
        NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
    }
    // A menu-bar (LSUIElement) app doesn't get foreground for free, so the
    // freshly-shown settings window can open behind whatever's frontmost. Pull
    // it to the front explicitly once it exists.
    DispatchQueue.main.async {
        NSApp.activate(ignoringOtherApps: true)
        let settings = NSApp.windows.first { w in
            (w.identifier?.rawValue.contains("Settings") ?? false)
                || (w.identifier?.rawValue.contains("Preferences") ?? false)
        }
        if let settings {
            settings.collectionBehavior.insert(.moveToActiveSpace)
            settings.makeKeyAndOrderFront(nil)
            settings.orderFrontRegardless()
        }
    }
}
