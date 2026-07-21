import SwiftUI

// MARK: - Activation View

struct ActivationView: View {

    @ObservedObject private var manager = LicenseManager.shared
    @ObservedObject private var lang = LanguageManager.shared

    @State private var rawInput = ""
    @State private var isActivating = false

    /// Sanitised + auto-formatted key: uppercase alphanumeric, groups of 5.
    /// Creem format: XXXXX-XXXXX-XXXXX-XXXXX-XXXXX (25 chars).
    private var formattedKey: String {
        let cleaned = rawInput.uppercased().filter { $0.isLetter || $0.isNumber }
        var result = ""
        for (i, ch) in cleaned.enumerated() {
            if i > 0 && i % 5 == 0 {
                result.append("-")
            }
            result.append(ch)
        }
        return String(result.prefix(29))
    }

    private var canSubmit: Bool {
        let cleaned = rawInput.uppercased().filter { $0.isLetter || $0.isNumber }
        return cleaned.count >= 25 && !isActivating
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 24)

            // Icon
            if let icon = NSImage(named: NSImage.applicationIconName) ?? NSApp.applicationIconImage {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: .black.opacity(0.15), radius: 10, y: 3)
            }

            Spacer().frame(height: 16)

            switch manager.status {
            case .activated:
                successContent
            case .error, .licenseExpired:
                errorContent
            default:
                inputContent
            }

            Spacer().frame(height: 16)

            Divider().padding(.horizontal, 40)

            Spacer().frame(height: 10)

            // Links
            HStack(spacing: 16) {
                Link(L.activationBuyLicense, destination: URL(string: "https://videoloom.pages.dev")!)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.blue)
                Text("·")
                    .foregroundStyle(.secondary)
                Link(L.activationContactSupport, destination: URL(string: "mailto:support@sshkc.top")!)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.blue)
            }

            Spacer().frame(height: 20)
        }
        .frame(width: 380)
        .fixedSize()
    }

    // MARK: - Input State

    private var inputContent: some View {
        Group {
            Text(L.activationTitle)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.primary)

            Spacer().frame(height: 6)

            Text(L.activationSubtitle)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            Spacer().frame(height: 18)

            // Input field
            HStack(spacing: 0) {
                TextField(L.activationPlaceholder, text: $rawInput)
                    .font(.system(size: 15, weight: .medium, design: .monospaced))
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.center)
                    .disabled(isActivating)
                    .onChange(of: rawInput) { _, newValue in
                        let cleaned = newValue.uppercased().filter { $0.isLetter || $0.isNumber }
                        if cleaned.count > 25 { rawInput = String(cleaned.prefix(25)) }
                    }
            }
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.6), .white.opacity(0.1)],
                            startPoint: .top, endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
            .padding(.horizontal, 60)

            if !rawInput.isEmpty {
                Spacer().frame(height: 6)
                Text(formattedKey)
                    .font(.system(size: 16, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.primary)
                    .animation(.default, value: formattedKey)
            }

            Spacer().frame(height: 18)

            // Status text (activating hint)
            if isActivating {
                HStack(spacing: 6) {
                    ProgressView().scaleEffect(0.65)
                    Text(L.activationVerifying)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer().frame(height: 14)
            }

            // Activate button
            Button(action: { submit() }) {
                if isActivating {
                    ProgressView()
                        .scaleEffect(0.7)
                        .frame(width: 140, height: 32)
                } else {
                    Text(L.activationActivateButton)
                        .frame(width: 140, height: 32)
                }
            }
            .buttonStyle(GlassButtonStyle(accent: Theme.blue))
            .disabled(!canSubmit)
            .opacity(canSubmit ? 1 : 0.45)
        }
    }

    // MARK: - Success State

    private var successContent: some View {
        Group {
            // Green checkmark
            ZStack {
                Circle()
                    .fill(Theme.green.opacity(0.12))
                    .frame(width: 56, height: 56)
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(Theme.green)
            }

            Spacer().frame(height: 14)

            Text(L.activationSuccess)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.primary)

            Spacer().frame(height: 20)

            Button(action: {
                manager.showActivation = false
            }) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.right")
                    Text(L.activationEnterApp)
                }
                .frame(width: 160, height: 34)
            }
            .buttonStyle(GlassButtonStyle(accent: Theme.green))
        }
    }

    // MARK: - Error State

    private var errorContent: some View {
        Group {
            // Error icon
            ZStack {
                Circle()
                    .fill(Theme.red.opacity(0.12))
                    .frame(width: 56, height: 56)
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(Theme.red)
            }

            Spacer().frame(height: 12)

            Text(L.activationFailed)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.primary)

            Spacer().frame(height: 8)

            // Error detail
            Text(manager.status.label)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
                .lineLimit(3)

            Spacer().frame(height: 18)

            Button(action: { resetToInput() }) {
                Text(L.activationRetry)
                    .frame(width: 100, height: 32)
            }
            .buttonStyle(GlassButtonStyle(accent: Theme.blue))
        }
    }

    // MARK: - Actions

    private func submit() {
        guard canSubmit else { return }
        let cleaned = rawInput.uppercased().filter { $0.isLetter || $0.isNumber }
        guard cleaned.count >= 25 else { return }
        let formatted = stride(from: 0, to: 25, by: 5)
            .map { i in
                let start = cleaned.index(cleaned.startIndex, offsetBy: i)
                let end = cleaned.index(start, offsetBy: 5, limitedBy: cleaned.endIndex) ?? cleaned.endIndex
                return String(cleaned[start..<end])
            }
            .joined(separator: "-")

        isActivating = true
        manager.status = .activating
        Task {
            await manager.activate(key: formatted)
            isActivating = false
        }
    }

    private func resetToInput() {
        rawInput = ""
        isActivating = false
        manager.status = .notActivated
    }
}

// MARK: - Preview

#Preview("Input") {
    ActivationView()
        .frame(width: 400, height: 420)
}

