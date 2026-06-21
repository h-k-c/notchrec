import RecorderEngine
import SwiftUI

/// Shared visual tokens and small reusable controls for the menu-bar UI.
/// Keeping these in one place lets the panel and settings views stay terse and
/// visually consistent.
enum Theme {
    static let panelWidth: CGFloat = 332
    static let corner: CGFloat = 12
    static let tileCorner: CGFloat = 10
    static let gap: CGFloat = 14
    static let inset: CGFloat = 16
}

extension View {
    /// Wraps content in a subtle grouped card.
    func card(padding: CGFloat = 12) -> some View {
        self
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )
    }
}

/// A selectable capture-mode tile (icon over label), Loom-style.
struct CaptureModeTile: View {
    let icon: String
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                Text(title)
                    .font(.caption)
                    .fontWeight(.medium)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: Theme.tileCorner, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.tileCorner, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 1.5)
            )
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A toggle row with an icon, a title, and an inline device picker that appears
/// when the toggle is on.
struct DeviceToggleRow: View {
    let icon: String
    let title: String
    @Binding var isOn: Bool
    let devices: [DeviceInfo]
    @Binding var selection: String?
    var disabled: Bool = false

    var body: some View {
        VStack(spacing: 8) {
            Toggle(isOn: $isOn) {
                Label {
                    Text(title)
                } icon: {
                    Image(systemName: icon)
                        .foregroundStyle(isOn ? Color.accentColor : .secondary)
                        .frame(width: 18)
                }
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(disabled)

            if isOn, !devices.isEmpty {
                Picker("", selection: $selection) {
                    ForEach(devices) { device in
                        Text(device.name).tag(Optional(device.id))
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .padding(.leading, 26)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
