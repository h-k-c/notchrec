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
        v.blendingMode = .withinWindow
        v.state = .active
        v.appearance = NSAppearance(named: .aqua)
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// Turns the host `NSWindow` into transparent, title-less chrome so the glass
/// reads as one piece — no separate title-bar block. Window dragging is handled
/// by a gesture on the header (see SettingsView.header), not by the background,
/// so controls like Slider work normally.
struct WindowConfigurator: NSViewRepresentable {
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
            w.appearance = NSAppearance(named: .aqua)
        }
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
