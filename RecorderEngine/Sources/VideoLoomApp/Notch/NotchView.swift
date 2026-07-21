import AppKit
import Combine
import SwiftUI

/// The main dynamic island SwiftUI view.
/// 1:1 reproduction of ping-island's VideoLoomIslandPanelView rendering.
struct NotchView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var lang = LanguageManager.shared
    @State private var isVisible: Bool = false

    private let cornerRadiusInsets = (
        opened: (top: CGFloat(19), bottom: CGFloat(24)),
        closed: (top: CGFloat(6), bottom: CGFloat(14))
    )

    private var topCornerRadius: CGFloat {
        viewModel.status == .opened ? cornerRadiusInsets.opened.top : cornerRadiusInsets.closed.top
    }
    private var bottomCornerRadius: CGFloat {
        viewModel.status == .opened ? cornerRadiusInsets.opened.bottom : cornerRadiusInsets.closed.bottom
    }
    private var currentNotchShape: NotchShape {
        if viewModel.isStaticPanel {
            // External screen: use closed corner radii for the compact notch-bar look.
            return NotchShape(topCornerRadius: cornerRadiusInsets.closed.top,
                              bottomCornerRadius: cornerRadiusInsets.closed.bottom)
        }
        return NotchShape(topCornerRadius: topCornerRadius, bottomCornerRadius: bottomCornerRadius)
    }
    private var notchSize: CGSize {
        if viewModel.isStaticPanel {
            // External screen: compact notch bar, tall enough for a single row of controls.
            return CGSize(width: viewModel.closedWidth, height: 48)
        }
        switch viewModel.status {
        case .closed, .popping: return viewModel.closedSize
        case .opened: return viewModel.openedSize
        }
    }

    private let openAnimation = Animation.spring(response: 0.28, dampingFraction: 0.82, blendDuration: 0)
    private let closeAnimation = Animation.spring(response: 0.30, dampingFraction: 1.0, blendDuration: 0)

    // MARK: - Body

    var body: some View {
        bodyContent
            .offset(y: viewModel.closedPresentationOffsetY)
            .opacity(isVisible ? 1 : 0)
            .preferredColorScheme(.dark)
            .onAppear { isVisible = !viewModel.shouldHideWindowPresentation }
            .onChange(of: viewModel.status) { _, _ in isVisible = !viewModel.shouldHideWindowPresentation }
    }

    private var bodyContent: some View {
        // Fill the window for centering, but the black background is only
        // applied inside styledNotchLayout (after clipShape).
        ZStack(alignment: .top) { VStack(spacing: 0) { styledNotchLayout } }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var styledNotchLayout: some View {
        let isOpened = viewModel.status == .opened
        let isStatic = viewModel.isStaticPanel
        return notchLayout
            .frame(maxWidth: notchSize.width, alignment: .top)
            .padding(.horizontal, isStatic ? 0 : (isOpened ? 10 : 0))
            .padding(.bottom, isStatic ? 0 : (isOpened ? 6 : 0))
            .background(.black)
            .clipShape(currentNotchShape)
            .overlay(alignment: .top) {
                if !isStatic {
                    Rectangle().fill(.black).frame(height: 1).padding(.horizontal, topCornerRadius)
                }
            }
            .frame(
                maxWidth: notchSize.width,
                maxHeight: isStatic ? notchSize.height : (isOpened ? notchSize.height : nil),
                alignment: .top
            )
            .animation((isOpened && !isStatic) ? openAnimation : closeAnimation, value: viewModel.status)
            .contentShape(Rectangle())
            .onTapGesture {
                guard !isStatic else { return }
                if isOpened {
                    viewModel.notchClose()
                } else {
                    viewModel.notchOpen(reason: .click)
                }
            }
    }

    // MARK: - Notch Layout

    @ViewBuilder
    private var notchLayout: some View {
        if viewModel.isStaticPanel {
            // External screen: recording controls packed directly
            // into the notch-shaped bar — just like the built-in screen's
            // closed state, but with all buttons visible inside.
            notchBarContent
        } else {
            // Built-in screen: header row + expandable content below.
            VStack(alignment: .leading, spacing: 0) {
                headerRow.frame(height: max(24, viewModel.closedSize.height)).zIndex(1)
                if viewModel.status == .opened {
                    contentView
                        .zIndex(0)
                }
            }
        }
    }

    /// External screen: controls packed into the notch-shaped bar.
    @ViewBuilder
    private var notchBarContent: some View {
        Group {
            if viewModel.justFinished {
                finishedRow
            } else {
                recordingPanel
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: - Header Row (closed state)

    @ViewBuilder
    private var headerRow: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            centerContent
            Spacer(minLength: 0)
        }
        .frame(height: viewModel.closedSize.height)
    }

    @ViewBuilder
    private var centerContent: some View {
        if viewModel.justFinished {
            // Compact finished indicator in closed state.
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.green)
                Text(L.notchSaved)
                    .font(.custom("AvenirNextCondensed-Medium", size: 10.4))
                    .foregroundStyle(.white.opacity(0.82))
                    .lineLimit(1)
            }
        } else if viewModel.isRecording {
            EmptyView()
        } else {
            // Idle: show app name.
            Text("VideoLoom")
                .font(.custom("AvenirNextCondensed-Medium", size: 10.4))
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
        }
    }

    // MARK: - Content View (Opened State)
    // 1:1 from VideoLoomIslandPanelView in ping-island.

    @ViewBuilder
    private var contentView: some View {
        Group {
            if viewModel.justFinished {
                finishedRow
                    .padding(.horizontal, 16)
                    .padding(.vertical, 0)
            } else {
                recordingPanel
                    .padding(.horizontal, 8)
                    .padding(.vertical, 0)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.black.opacity(0.44))
        )
        .background(GeometryReader { geo in Color.clear.preference(key: OpenedPanelContentHeightPreferenceKey.self, value: geo.size.height) })
        .onPreferenceChange(OpenedPanelContentHeightPreferenceKey.self) { height in
            guard viewModel.status == .opened else { viewModel.updateOpenedMeasuredHeight(nil); return }
            viewModel.updateOpenedMeasuredHeight(height > 0 ? viewModel.closedSize.height + height + 6 : nil)
        }
    }

    // MARK: - Recording Panel (1:1 from VideoLoomIslandPanelView.recordingPanel)
    // Single row: status tag + timer + primary controls (pause / mic / camera / stop).
    // Tapping expands to reveal auxiliary tools (annotate / screenshot).

    @ViewBuilder
    private var recordingPanel: some View {
        HStack(spacing: 5) {
            Spacer(minLength: 0)
            statCluster
            Spacer(minLength: 0).frame(maxWidth: 10)
            controlButtons
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .onTapGesture { isPanelExpanded.toggle() }
        .animation(.easeOut(duration: 0.2), value: isPanelExpanded)
    }

    @State private var isPanelExpanded = false

    // MARK: - Stat Cluster (1:1 from VideoLoomIslandPanelView.statCluster)

    @ViewBuilder
    private var statCluster: some View {
        let isPaused = viewModel.isPaused
        let tint: PluginTint = isPaused ? .yellow : .red

        HStack(spacing: 5) {
            // Status tag — colored indicator + label as one pill
            HStack(spacing: 3) {
                Image(systemName: isPaused ? "pause.circle.fill" : "record.circle.fill")
                    .font(.system(size: 7.5))
            }
            .foregroundStyle(tintColor(tint))
            .padding(.horizontal, 4)
            .padding(.vertical, 1.5)
            .background(
                Capsule().fill(tintColor(tint).opacity(0.16))
            )

            // Live timer
            Text(formatTimer(viewModel.elapsed))
                .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(0.92))
                .frame(minWidth: 52)
        }
        .fixedSize()
    }

    // MARK: - Control Buttons (1:1 from VideoLoomIslandPanelView.controlButtons)

    @ViewBuilder
    private var controlButtons: some View {
        // Always visible: pause, mic, camera
        peekIconButton(
            icon: viewModel.isPaused ? "play.fill" : "pause.fill",
            tint: viewModel.isPaused ? .green : .default,
            action: { viewModel.togglePause() }
        )
        peekIconButton(
            icon: viewModel.micEnabled ? "mic.fill" : "mic.slash.fill",
            tint: viewModel.micEnabled ? .green : .default,
            action: { viewModel.toggleMic() }
        )
        peekIconButton(
            icon: viewModel.cameraEnabled ? "video.fill" : "video.slash.fill",
            tint: viewModel.cameraEnabled ? .green : .default,
            action: { viewModel.toggleCamera() }
        )
        // Auxiliary tools behind expand tap: annotate + screenshot
        if isPanelExpanded {
            peekIconButton(
                icon: viewModel.annotating ? "pencil.tip" : "pencil.tip.crop.circle",
                tint: viewModel.annotating ? .green : .default,
                action: { viewModel.toggleAnnotate() }
            )
            peekIconButton(
                icon: "camera.fill",
                tint: .default,
                action: { viewModel.screenshot() }
            )
        }
        // Stop button always last
        peekIconButton(
            icon: "stop.fill",
            tint: .red,
            action: { viewModel.toggleRecording() }
        )
    }

    // MARK: - peekIconButton (1:1 from VideoLoomIslandPanelView.peekIconButton)

    private func peekIconButton(icon: String, tint: PluginTint, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(tint == .default ? .white.opacity(0.85) : tintColor(tint))
                .frame(width: 14, height: 14)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(tint == .default ? .white.opacity(0.08) : tintColor(tint).opacity(0.16))
                )
        }
        .buttonStyle(NotchPressStyle())
    }

    // MARK: - Finished Row (1:1 from VideoLoomIslandPanelView.finishedRow)

    @ViewBuilder
    private var finishedRow: some View {
        HStack(spacing: 5) {
            HStack(spacing: 3) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(tintColor(.green))
                Text(L.notchSaved)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
            }
            .fixedSize()

            if let name = viewModel.lastOutput?.lastPathComponent {
                Text(name)
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.4))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .layoutPriority(-1)
            }

            Spacer(minLength: 4)

            finishedButton(icon: "folder.fill", label: L.notchOpen, tint: .blue) {
                viewModel.revealFile()
            }
            finishedButton(icon: "checkmark.circle.fill", label: L.notchDone, tint: .green) {
                viewModel.dismissFinished()
            }
        }
    }

    private func finishedButton(icon: String, label: String, tint: PluginTint, action: @escaping () -> Void) -> some View {
        let isDismiss = tint == .green
        return Button(action: action) {
            HStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.system(size: 8, weight: .semibold))
                Text(label)
                    .font(.system(size: 9, weight: .semibold))
            }
            .fixedSize()
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background(
                Capsule().fill(tintColor(tint).opacity(isDismiss ? 0.28 : 0.16))
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Helpers

    /// Format timer as HH:MM:SS matching the original Timer text style.
    private func formatTimer(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    private func tintColor(_ tint: PluginTint) -> Color {
        switch tint {
        case .default: return .white
        case .green:   return .green
        case .yellow:  return .yellow
        case .red:     return .red
        case .blue:    return Color(red: 0.4, green: 0.7, blue: 1.0)
        case .orange:  return .orange
        case .purple:  return .purple
        }
    }
}

// MARK: - Press Animation Style

struct NotchPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.90 : 1.0)
            .opacity(configuration.isPressed ? 0.80 : 1.0)
            .animation(.easeOut(duration: 0.05), value: configuration.isPressed)
    }
}

// MARK: - Plugin Tint

enum PluginTint: Equatable {
    case `default`, green, yellow, red, blue, orange, purple
}

// MARK: - Preference Key

private struct OpenedPanelContentHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
