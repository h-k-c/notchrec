import RecorderEngine
import SwiftUI

/// Shared visual tokens and frosted-glass controls for the menu-bar UI.
/// Everything is tile/chip based — no dropdown pickers, no switches — over a
/// translucent `.ultraThinMaterial` so the panel reads as soft frosted glass.
enum Theme {
    static let panelWidth: CGFloat = 340
    static let tile: CGFloat = 12
    static let chip: CGFloat = 9
    static let gap: CGFloat = 12
    static let inset: CGFloat = 16
}

/// Frosted, selectable tile: an icon over a label. Used for capture-mode and
/// on/off capture toggles. Highlights with the accent colour when active.
struct GlassTile: View {
    let icon: String
    let title: String
    let isActive: Bool
    var accent: Color = .accentColor
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                Text(title)
                    .font(.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: Theme.tile, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: Theme.tile, style: .continuous)
                        .fill(accent.opacity(isActive ? 0.20 : 0))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: Theme.tile, style: .continuous)
                    .strokeBorder(isActive ? accent : Color.primary.opacity(0.08),
                                  lineWidth: isActive ? 1.8 : 1)
            )
            .foregroundStyle(isActive ? accent : .primary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
    }
}

/// Frosted, selectable pill for picking one item from a set (a display, window,
/// app, or device) — the tile-based replacement for a dropdown.
struct GlassChip: View {
    let title: String
    let isSelected: Bool
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background {
                    ZStack {
                        RoundedRectangle(cornerRadius: Theme.chip, style: .continuous)
                            .fill(.ultraThinMaterial)
                        RoundedRectangle(cornerRadius: Theme.chip, style: .continuous)
                            .fill(Color.accentColor.opacity(isSelected ? 0.22 : 0))
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.chip, style: .continuous)
                        .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.08),
                                      lineWidth: isSelected ? 1.5 : 1)
                )
                .foregroundStyle(isSelected ? Color.accentColor : .primary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

/// A scrollable two-column grid of `GlassChip`s. Used for source/device pickers
/// that may hold more than a couple of items (windows, apps).
struct ChipGrid<Item: Identifiable>: View {
    let items: [Item]
    let title: (Item) -> String
    let isSelected: (Item) -> Bool
    let select: (Item) -> Void
    var maxHeight: CGFloat = 132
    var disabled: Bool = false

    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(items) { item in
                    GlassChip(title: title(item), isSelected: isSelected(item), disabled: disabled) {
                        select(item)
                    }
                }
            }
            .padding(.vertical, 1)
        }
        .frame(maxHeight: min(maxHeight, items.count <= 2 ? 44 : maxHeight))
        .scrollIndicators(.never)
    }
}
