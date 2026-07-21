import AppKit
import RecorderEngine
import SwiftUI

/// Natural widths of the pill's side groups, keyed by group name.
private struct SideWidthsKey: PreferenceKey {
    static let defaultValue: [String: CGFloat] = [:]
    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue()) { max($0, $1) }
    }
}

// MARK: - Setup bar

struct SetupBar: View {
    @ObservedObject var model: RecorderViewModel
    @ObservedObject private var lang = LanguageManager.shared
    @Binding var collapsed: Bool
    @State private var sideWidth: CGFloat = 0

    private enum Layout {
        static let collapsedWidth: CGFloat = 48   // Stitch: h-12 w-12 = 48pt orb
        static let pillHeight: CGFloat = 48        // Stitch: control-bar-height = 48px
        static let collapseButtonWidth: CGFloat = 20
        static let collapseButtonHeight: CGFloat = 34
    }

    /// Collapse/expand switches instantly — no transition. Animating this
    /// requires the AppKit window frame and the SwiftUI content to move in
    /// lockstep, and the resize feedback loop between them (window resize →
    /// hosting-view relayout → new size report → window resize) made every
    /// attempt smear. A clean cut beats a messy morph. The record button sits
    /// at the pill's geometric center, which is also the window's resize
    /// anchor, so the orb appears exactly where the button was.
    var body: some View {
        ZStack {
            if collapsed {
                expandOrb
            } else {
                expandedRow.fixedSize()
            }
        }
        .frame(height: Layout.pillHeight)
        .pillGlass()
    }

    /// Sources on the left, record button in the middle, devices and utilities
    /// on the right. Both sides are padded to the same width (the wider one),
    /// so the record button sits at the exact geometric center.
    private var expandedRow: some View {
        HStack(spacing: 4) {   // Stitch: gap-element-gap = 4px between groups
            sideGroup("left", alignment: .leading) {
                screenMenu
                regionMenu
                WindowAppMenu(model: model)
            }
            PillDivider()
            RecordButton(model: model)
            PillDivider()
            sideGroup("right", alignment: .trailing) {
                cameraMenu
                soundMenu
                gearMenu
                collapseButton
            }
        }
        .padding(.horizontal, 8)   // Stitch: container-padding = 8px
        .onPreferenceChange(SideWidthsKey.self) { widths in
            sideWidth = widths.values.max() ?? 0
        }
    }

    /// Measures the group's natural width and stretches it to `sideWidth`,
    /// keeping icons hugged to the pill's outer edge.
    private func sideGroup<C: View>(
        _ name: String,
        alignment: Alignment,
        @ViewBuilder _ content: () -> C
    ) -> some View {
        HStack(spacing: 4) { content() }   // Stitch: gap-unit = 4px within groups
            .background(GeometryReader { g in
                Color.clear.preference(key: SideWidthsKey.self, value: [name: g.size.width])
            })
            .frame(minWidth: sideWidth > 0 ? sideWidth : nil, alignment: alignment)
    }

    private var expandOrb: some View {
        ApertureOrb(diameter: Layout.collapsedWidth)
            .contentShape(Circle())
            .onTapGesture { collapsed = false }
            .help(L.setupExpandVideoLoom)
    }

    private var collapseButton: some View {
        Button { collapsed = true } label: {
            // Stitch: keyboard_arrow_left → chevron.left
            Image(systemName: "chevron.left")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: Layout.collapseButtonWidth, height: Layout.collapseButtonHeight)
                .foregroundStyle(Theme.inkDim)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L.setupCollapseToOrb)
    }

    // MARK: - Capture Modes

    private var screenMenu: some View {
        let rows: [MenuRow] = model.displays.map { d in
            .item(label: "\(d.name) · \(d.width)×\(d.height)",
                  checked: model.sourceSelection.kind == .display && model.sourceSelection.displayID == d.id,
                  icon: deviceGlyph(d.name, fallback: "display"),
                  action: {
                      model.sourceSelection.kind = .display
                      model.sourceSelection.displayID = d.id
                  })
        }
        return IconMenu(disabled: model.displays.isEmpty, rows: rows) {
            SourceIcon(systemName: "display",
                       detailGlyph: model.sourceSelection.kind == .display ? deviceGlyph(selectedDisplayName, fallback: "display") : nil,
                       accent: Theme.blue,
                       isActive: model.sourceSelection.kind == .display,
                       restAccent: true)
        }
        .help(L.setupScreenLabel(selectedDisplayName ?? L.setupBuiltin))
    }

    private var regionMenu: some View {
        Button {
            model.selectRegion()
        } label: {
            SourceIcon(systemName: "crop",
                       detailGlyph: model.sourceSelection.kind == .region ? "viewfinder" : nil,
                       accent: Theme.cyan,
                       isActive: model.sourceSelection.kind == .region,
                       restAccent: true)
        }
        .buttonStyle(.plain)
        .disabled(model.displays.isEmpty)
        .help(model.sourceSelection.kind == .region ? L.setupRegionReselect : L.setupSelectRegion)
    }

    // MARK: - Device Pickers

    private var cameraMenu: some View {
        var rows: [MenuRow] = [
            .item(label: L.setupCameraOff, checked: !model.deviceConfig.cameraEnabled, icon: "video.slash.fill",
                  action: { model.deviceConfig.cameraEnabled = false })
        ]
        for c in model.cameras {
            rows.append(.item(label: c.name,
                              checked: model.deviceConfig.cameraEnabled && model.deviceConfig.cameraID == c.id,
                              icon: deviceGlyph(c.name, fallback: "camera.fill"),
                              action: {
                                  model.deviceConfig.cameraID = c.id
                                  model.deviceConfig.cameraEnabled = true
                              }))
        }
        rows.append(.separator)
        rows.append(.item(label: L.settingsBubble, checked: model.settings.cameraStyle == .bubble, icon: "circle.dashed",
                          action: { model.settings.cameraStyle = .bubble }))
        rows.append(.item(label: L.settingsCutout, checked: model.settings.cameraStyle == .cutout, icon: "person.and.background.dotted",
                          action: { model.settings.cameraStyle = .cutout }))

        return IconMenu(disabled: model.cameras.isEmpty, rows: rows) {
            SourceIcon(systemName: model.deviceConfig.cameraEnabled ? "video.fill" : "video.slash.fill",
                       detailGlyph: model.deviceConfig.cameraEnabled ? deviceGlyph(selectedCameraName, fallback: "camera.fill") : nil,
                       accent: Theme.cyan,
                       isActive: model.deviceConfig.cameraEnabled)
        }
        .help(L.setupCameraLabel(model.deviceConfig.cameraEnabled ? (selectedCameraName ?? L.setupDefault) : L.commonOff))
    }

    /// Microphone picker and system-audio toggle in a single slot — both are
    /// "sound in the recording", and separate icons made the pill too long.
    private var soundMenu: some View {
        let micOn = model.deviceConfig.micEnabled
        let sysOn = model.deviceConfig.systemAudioEnabled
        var rows: [MenuRow] = [
            .item(label: L.setupMicOff, checked: !micOn, icon: "mic.slash.fill",
                  action: { model.deviceConfig.micEnabled = false })
        ]
        for m in model.microphones {
            rows.append(.item(label: m.name,
                              checked: micOn && model.deviceConfig.micID == m.id,
                              icon: deviceGlyph(m.name, fallback: "mic.fill"),
                              action: {
                                  model.deviceConfig.micID = m.id
                                  model.deviceConfig.micEnabled = true
                              }))
        }
        rows.append(.separator)
        rows.append(.item(label: L.setupSystemAudio, checked: sysOn,
                          icon: sysOn ? "speaker.wave.2.fill" : "speaker.slash.fill",
                          action: { model.deviceConfig.systemAudioEnabled.toggle() }))

        return IconMenu(disabled: model.microphones.isEmpty, rows: rows) {
            SourceIcon(systemName: micOn ? "mic.fill" : (sysOn ? "speaker.wave.2.fill" : "mic.slash.fill"),
                       detailGlyph: micOn && sysOn ? "waveform" : nil,
                       accent: Theme.green,
                       isActive: micOn || sysOn)
        }
        .help(L.setupAudioLabel(micOn: micOn, sysOn: sysOn))
    }

    private var gearMenu: some View {
        Menu {
            Button(L.setupSettings) { openSettings() }
            Divider()
            Button(L.setupQuitVideoLoom) { NSApplication.shared.terminate(nil) }
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 34, height: 34)
                .foregroundStyle(Theme.inkDim)
                .contentShape(Rectangle())
        }
        .modifier(BareMenu(disabled: false))
        .help(L.setupMoreOptions)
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
        model.displays.first(where: { $0.id == model.sourceSelection.displayID })?.name
    }
    private var selectedCameraName: String? {
        model.cameras.first(where: { $0.id == model.deviceConfig.cameraID })?.name
    }
    private var selectedMicName: String? {
        model.microphones.first(where: { $0.id == model.deviceConfig.micID })?.name
    }
}

// MARK: - Window / App menu (extracted)

private struct WindowAppMenu: View {
    @ObservedObject var model: RecorderViewModel

    var body: some View {
        var rows: [MenuRow] = [.header(L.setupApps)]
        if model.applications.isEmpty {
            rows.append(.item(label: L.setupNoApps, checked: false, action: {}))
        } else {
            for a in model.applications {
                rows.append(.item(label: "\(a.name) (\(a.windowCount))",
                                  checked: model.sourceSelection.kind == .application && model.sourceSelection.appBundleID == a.id,
                                  action: {
                                      model.sourceSelection.kind = .application
                                      model.sourceSelection.appBundleID = a.id
                                  }))
            }
        }
        rows.append(.separator)
        rows.append(.header(L.setupWindows))
        if model.windows.isEmpty {
            rows.append(.item(label: L.setupNoWindows, checked: false, action: {}))
        } else {
            for w in model.windows {
                rows.append(.item(label: windowLabel(w),
                                  checked: model.sourceSelection.kind == .window && model.sourceSelection.windowID == w.id,
                                  action: {
                                      model.sourceSelection.kind = .window
                                      model.sourceSelection.windowID = w.id
                                  }))
            }
        }

        return IconMenu(disabled: false, rows: rows) {
            SourceIcon(systemName: "macwindow.on.rectangle",
                       appIcon: currentIcon,
                       accent: Theme.purple,
                       isActive: isActive,
                       restAccent: true)
        }
        .help(L.setupWindowAppLabel(displayName ?? L.setupNone))
    }

    private var isActive: Bool {
        model.sourceSelection.kind == .window || model.sourceSelection.kind == .application
    }

    private var currentIcon: NSImage? {
        switch model.sourceSelection.kind {
        case .application: return appIcon(for: model.sourceSelection.appBundleID)
        case .window:
            let bundle = model.windows.first(where: { $0.id == model.sourceSelection.windowID })?.bundleID
            return appIcon(for: bundle)
        default: return nil
        }
    }

    private var displayName: String? {
        switch model.sourceSelection.kind {
        case .application: return model.applications.first(where: { $0.id == model.sourceSelection.appBundleID })?.name
        case .window:
            guard let w = model.windows.first(where: { $0.id == model.sourceSelection.windowID }) else { return nil }
            return w.appName.isEmpty ? w.title : w.appName
        default: return nil
        }
    }

    private func windowLabel(_ w: WindowInfo) -> String {
        let title = w.title.isEmpty ? "Untitled" : w.title
        return w.appName.isEmpty ? title : "\(w.appName) · \(title)"
    }
}

// MARK: - Record button (compact circle + red recording dot)

private struct RecordButton: View {
    @ObservedObject var model: RecorderViewModel
    @State private var pressed = false
    @State private var circleScale: CGFloat = 1.0

    // Stitch HTML: linearGradient #3b82f6→#2563eb
    private static let gradTop = Color(red: 0.231, green: 0.510, blue: 0.965) // #3B82F6
    private static let gradBot = Color(red: 0.145, green: 0.388, blue: 0.922) // #2563EB

    private var isRecording: Bool {
        if case .recording = model.state { return true }
        return false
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
            HStack(spacing: 4) {
                // Blue gradient circle with video icon
                ZStack {
                    Circle()
                        .fill(LinearGradient(
                            colors: [Self.gradTop, Self.gradBot],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                    Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1)
                    Image(systemName: "video.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 30, height: 30)
                .scaleEffect(circleScale)

                // Small red recording dot (only visible when recording)
                if isRecording {
                    Circle()
                        .fill(Theme.red)
                        .frame(width: 8, height: 8)
                        .transition(.opacity)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .scaleEffect(pressed ? 0.92 : 1)
        .animation(Theme.spring, value: pressed)
        .animation(.easeInOut(duration: 0.2), value: isRecording)
        .disabled(isBusy)
        .opacity(isBusy ? 0.5 : 1)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.0).repeatForever(autoreverses: true)) {
                circleScale = 1.05
            }
        }
        .help(isRecording ? L.setupStopRecording : L.setupStartRecording)
    }
}
