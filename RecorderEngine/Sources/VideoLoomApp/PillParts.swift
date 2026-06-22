import AppKit
import SwiftUI

// MARK: - Small pieces

/// Breathing record dot (`@keyframes breathe`).
struct PulsingDot: View {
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
struct Timecode: View {
    let seconds: TimeInterval

    var body: some View {
        let total = Int(seconds)
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        HStack(spacing: 0) {
            digits(h); sep(); digits(m); sep(); digits(s)
        }
        .font(.system(size: 19, weight: .medium, design: .monospaced))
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
struct MicMeter: View {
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
struct IconMenu<Icon: View, MenuContent: View>: View {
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
struct BareMenu: ViewModifier {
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
