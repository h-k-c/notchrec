import AppKit
import SwiftUI

// MARK: - Glass button

/// A small frosted capsule button matching the cards — accent text on thin
/// material with an accent rim, pressing scales it slightly.
struct GlassButtonStyle: ButtonStyle {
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
struct GlassSegmented<Value: Hashable>: View {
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
struct SettingsCard<Content: View>: View {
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

/// Light frosted-glass backdrop — a fixed blur (`.withinWindow`) that doesn't
/// composite the live desktop, so it's fast and looks consistent whether the
/// window is focused or not.
struct SettingsGlass: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        v.appearance = NSAppearance(named: .aqua)
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// Turns the host `NSWindow` into transparent, title-less chrome so the glass
/// reads as one piece — and keeps it on screen.
///
/// This runs for *both* settings windows: the AppKit one created in
/// `AppDelegate` and the one SwiftUI's `Settings` scene makes. The SwiftUI
/// scene stores its frame under `NSWindow Frame com_apple_SwiftUI_Settings_window`
/// and happily restores a frame that is off-screen (y = -252 in practice), which
/// is why the settings header kept disappearing. Clearing the autosave name and
/// clamping on every resize fixes it for both.
struct WindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { SettingsWindowChrome() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

final class SettingsWindowChrome: NSView {
    private var resizeObserver: NSObjectProtocol?
    private var closeObserver: NSObjectProtocol?
    private var isClamping = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window, resizeObserver == nil else { return }

        // 1. Stop AppKit from restoring a stale (off-screen) frame.
        window.setFrameAutosaveName("")

        // 2. Sit above the overlays instead of hiding them. The pill is at
        //    `.popUpMenu` (101) and the notch panel at `.mainMenu + 3`, so a
        //    normal (level 0) window can never win — raising the settings
        //    window means settings and the pill simply coexist.
        window.level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)

        // 3. Transparent, title-less chrome — or an opaque window when the
        //    plain (non-vibrancy) style is selected.
        let plain = SettingsView.plainStyle
        window.isOpaque = plain
        window.backgroundColor = plain ? .windowBackgroundColor : .clear
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.styleMask.insert(.fullSizeContentView)

        // The window is created with [.titled, .closable]; AppKit still draws
        // the miniaturise / zoom buttons but leaves them greyed out. Hiding
        // them is cleaner than pretending they work (the window sizes itself
        // to its content, so zoom is meaningless here).
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true

        // 4. Keep it inside the screen it actually lives on.
        clamp(window)
        resizeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification, object: window, queue: .main
        ) { [weak self, weak window] _ in
            guard let self, let window else { return }
            self.clamp(window)
        }


    }

    private func clamp(_ w: NSWindow) {
        guard !isClamping else { return }
        let mouse = NSEvent.mouseLocation
        let screen = w.screen
            ?? NSScreen.screens.first { $0.frame.contains(mouse) }
            ?? NSScreen.main
        guard let screen else { return }
        let visible = screen.visibleFrame
        let margin: CGFloat = 16

        isClamping = true
        defer { isClamping = false }

        var f = w.frame
        f.size.height = min(f.height, visible.height - margin * 2)
        if f.maxY > visible.maxY - margin { f.origin.y = visible.maxY - margin - f.height }
        if f.origin.y < visible.minY + margin { f.origin.y = visible.minY + margin }
        if f.origin.x > visible.maxX - f.width - margin { f.origin.x = visible.maxX - f.width - margin }
        if f.origin.x < visible.minX + margin { f.origin.x = visible.minX + margin }

        if !NSEqualRects(f, w.frame) { w.setFrame(f, display: true) }
    }

    deinit {
        if let resizeObserver { NotificationCenter.default.removeObserver(resizeObserver) }
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
    }
}
