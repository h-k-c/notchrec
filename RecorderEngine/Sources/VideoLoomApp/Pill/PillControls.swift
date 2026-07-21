import AppKit
import SwiftUI

// MARK: - Source icon button (setup bar)

/// Icon button for a capture mode / device picker. Inactive it's a dim glyph;
/// active it lights up in its category `accent` (tinted glyph, filled chip,
/// accent border) and shows what's selected to the right — a chosen window/app's
/// small full-colour `appIcon`, or a small accent `detailGlyph` (device type) for
/// the other pickers. The detail is the only thing that nudges the width.
struct SourceIcon: View {
    var systemName: String
    var appIcon: NSImage? = nil
    var detailGlyph: String? = nil
    var accent: Color = Theme.blueLt
    var isActive: Bool = false
    var iconSize: CGFloat = 15
    /// When true, the glyph keeps a soft wash of its `accent` even at rest (used by
    /// the mutually-exclusive source selectors, so the toolbar reads as a colour
    /// palette instead of a row of grey). On/off device toggles leave this off so
    /// an *off* control still reads as muted, not lit.
    var restAccent: Bool = false

    @State private var hovering = false

    private var hasDetail: Bool { appIcon != nil || detailGlyph != nil }

    /// Glyph colour across rest / hover / active.
    /// Stitch: active = white glyph on solid accent circle (not accent-tinted glyph).
    private var glyphColor: Color {
        if isActive { return .white }
        if hovering { return restAccent ? accent : Theme.ink }
        return restAccent ? accent : Theme.inkDim
    }

    var body: some View {
        // Wrap in ZStack so macOS Menu treats this as a single element and doesn't
        // strip the trailing detail glyph / app icon (macOS keeps the first child
        // only when a Menu label has multiple siblings).
        ZStack {
            HStack(spacing: 4) {
                Image(systemName: systemName)
                    .font(.system(size: iconSize, weight: .semibold))
                    .foregroundStyle(glyphColor)
                Group {
                    if let appIcon {
                        Image(nsImage: appIcon)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 15, height: 15)
                    } else if let detailGlyph {
                        // A small colour-tinted tile so the device glyph reads as a
                        // finished "icon block", matching the full-colour app icon.
                        Image(systemName: detailGlyph)
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 16, height: 16)
                            .background(
                                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                    .fill(accent.gradient)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5)
                            )
                            // The tile springs in when it changes, rather than swapping hard.
                            .id(detailGlyph)
                            .transition(.scale(scale: 0.4).combined(with: .opacity))
                    }
                }
            }
        }
        .padding(.horizontal, hasDetail ? 7 : 0)
        .frame(minWidth: 34, maxHeight: .infinity)
        // Stitch: active = solid accent fill (full opacity), no border stroke.
        // Inactive/hover keeps the subtle fill/border behaviour unchanged.
        .background(
            Capsule(style: .continuous)
                .fill(isActive ? accent
                      : (hovering ? (restAccent ? accent.opacity(0.14) : Theme.hover) : .clear))
                .padding(.vertical, 4)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Color.clear, lineWidth: 1)
                .padding(.vertical, 4)
        )
        .contentShape(Rectangle())
        // A gentle pop the moment a picker becomes active, so selecting feels
        // tactile instead of a hard colour flash.
        .scaleEffect(isActive ? 1.0 : 0.97)
        .animation(.spring(response: 0.34, dampingFraction: 0.62), value: isActive)
        .animation(.spring(response: 0.34, dampingFraction: 0.62), value: detailGlyph)
        .animation(.spring(response: 0.34, dampingFraction: 0.62), value: hasDetail)
        .onHover { hovering = $0 }
    }
}

/// Resolve an application's icon from its bundle identifier (full colour).
@MainActor
func appIcon(for bundleID: String?) -> NSImage? {
    guard let bundleID,
          let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
    else { return nil }
    return NSWorkspace.shared.icon(forFile: url.path)
}

// MARK: - Circular control button (recording bar)

/// Round, borderless control glyph used along the recording bar (pause, mic,
/// screenshot, …). `stop` style gives it the red-tinted destructive look.
struct CircleControl: View {
    let systemName: String
    var size: CGFloat = 38
    var iconSize: CGFloat = 14
    var stop: Bool = false
    /// Lit state — tints the glyph and fills the circle in the accent (used by
    /// the annotate toggle while the pen overlay is active).
    var active: Bool = false
    var accent: Color = Theme.blue
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: iconSize, weight: .semibold))
                .frame(width: size, height: size)
                .foregroundStyle(foreground)
                .background(
                    Circle().fill(fill)
                )
                .contentShape(Circle())
        }
        .buttonStyle(SpringPress())
        .onHover { hovering = $0 }
    }

    private var foreground: Color {
        if stop { return Theme.red }
        if active { return accent }
        return hovering ? Theme.ink : Theme.inkDim
    }

    private var fill: Color {
        if stop { return Theme.red.opacity(hovering ? 0.26 : 0.14) }
        if active { return accent.opacity(0.20) }
        return hovering ? Theme.hover : .clear
    }
}

/// Plain button chrome plus an elastic shrink-on-press, matching the widget's
/// `.spring` tap animation.
struct SpringPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.84 : 1)
            .animation(Theme.spring, value: configuration.isPressed)
    }
}
