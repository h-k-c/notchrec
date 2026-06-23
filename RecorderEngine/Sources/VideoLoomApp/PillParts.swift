import AppKit
import SwiftUI

// MARK: - Small pieces

/// Breathing record dot with a soft halo ring that pulses outward — the "live"
/// signal. The core dot stays solid; the halo expands and fades so the eye is
/// drawn to it without it flickering distractingly.
struct PulsingDot: View {
    let color: Color
    let pulsing: Bool
    var size: CGFloat = 9
    @State private var on = false

    var body: some View {
        ZStack {
            // Expanding halo (recording only).
            Circle()
                .fill(color)
                .frame(width: size, height: size)
                .scaleEffect(pulsing && on ? 2.4 : 1)
                .opacity(pulsing && on ? 0 : 0.45)
            // Solid core with a faint breath.
            Circle()
                .fill(color)
                .frame(width: size, height: size)
                .scaleEffect(pulsing && on ? 0.82 : 1)
        }
        .animation(pulsing ? .easeOut(duration: 1.1).repeatForever(autoreverses: false) : .default,
                   value: on)
        .onAppear { on = true }
    }
}

/// Monospaced HH:MM:SS timer.
struct Timecode: View {
    let seconds: TimeInterval
    var size: CGFloat = 19
    var tint: Color = Theme.ink

    var body: some View {
        let total = Int(seconds)
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        HStack(spacing: 0) {
            digits(h); sep(); digits(m); sep(); digits(s)
        }
        .font(.system(size: size, weight: .semibold, design: .monospaced))
        .foregroundStyle(tint)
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
        Text(":").foregroundStyle(tint.opacity(0.35)).padding(.horizontal, 1)
    }
}

/// Live mic waveform — a centred, mirror-symmetric run of bars that ripple like a
/// real level meter. Currently driven by layered sine motion (not the actual
/// audio signal); wiring real mic power is a follow-up.
struct MicMeter: View {
    let active: Bool
    var bars: Int = 9

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: active ? "mic.fill" : "mic.slash.fill")
                .font(.system(size: 14))
                .foregroundStyle(active ? Theme.green : Theme.red.opacity(0.7))
            TimelineView(.animation) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                HStack(alignment: .center, spacing: 2.5) {
                    ForEach(0..<bars, id: \.self) { i in
                        Capsule()
                            .fill(active ? Theme.green : Color.black.opacity(0.16))
                            .frame(width: 3, height: barHeight(i, t))
                    }
                }
                .frame(height: 20, alignment: .center)
            }
        }
        .padding(.horizontal, 5)
        .animation(.easeInOut(duration: 0.3), value: active)
    }

    /// Taller in the middle (envelope) with two overlaid sine waves for an organic
    /// ripple; flat minimum when muted.
    private func barHeight(_ i: Int, _ t: Double) -> CGFloat {
        guard active else { return 3 }
        let mid = Double(bars - 1) / 2
        let envelope = 1 - abs(Double(i) - mid) / (mid + 1) * 0.55
        let wave = abs(sin(t * 4.2 + Double(i) * 0.7)) * 0.7
                 + abs(sin(t * 2.3 + Double(i) * 1.3)) * 0.3
        return 3 + CGFloat(16 * envelope * wave)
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
