import SwiftUI

// MARK: - Activation View

struct ActivationView: View {

    @ObservedObject private var manager = LicenseManager.shared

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
        return String(result.prefix(29)) // 5×5 + 4 dashes = 29 chars max
    }

    private var canSubmit: Bool {
        let cleaned = rawInput.uppercased().filter { $0.isLetter || $0.isNumber }
        return cleaned.count >= 25 && !isActivating
    }

    var body: some View {
        VStack(spacing: 0) {
                Spacer().frame(height: 20)

                // Icon
                if let icon = NSImage(named: NSImage.applicationIconName) ?? NSApp.applicationIconImage {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
                }

                Spacer().frame(height: 18)

                // Title
                Text("激活 VideoLoom")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.primary)

                Spacer().frame(height: 6)

                Text("输入购买后收到的激活码")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)

                Spacer().frame(height: 20)

                // Input
                HStack(spacing: 0) {
                    TextField("XXXXX-XXXXX-XXXXX-XXXXX-XXXXX", text: $rawInput)
                        .font(.system(size: 15, weight: .medium, design: .monospaced))
                        .textFieldStyle(.plain)
                        .multilineTextAlignment(.center)
                        .onChange(of: rawInput) { _, newValue in
                            // Strip non-alphanumeric; enforce max 25 raw chars (Creem format)
                            let cleaned = newValue.uppercased().filter { $0.isLetter || $0.isNumber }
                            if cleaned.count > 25 { rawInput = String(cleaned.prefix(25)) }
                            else if cleaned != newValue.uppercased().filter({ $0.isLetter || $0.isNumber }) && cleaned == newValue.filter({ $0.isLetter || $0.isNumber }) {
                                // Avoid infinite loop: only reset if we stripped hyphens/spaces
                            }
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

                // Display formatted preview
                if !rawInput.isEmpty {
                    Spacer().frame(height: 6)
                    Text(formattedKey)
                        .font(.system(size: 16, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.primary)
                        .animation(.default, value: formattedKey)
                }

                Spacer().frame(height: 18)

                // Activate button
                Button(action: { submit() }) {
                    if isActivating {
                        ProgressView()
                            .scaleEffect(0.7)
                            .frame(width: 140, height: 32)
                    } else {
                        Text("激活")
                            .frame(width: 140, height: 32)
                    }
                }
                .buttonStyle(GlassButtonStyle(accent: Theme.blue))
                .disabled(!canSubmit)
                .opacity(canSubmit ? 1 : 0.45)

                Spacer().frame(height: 14)

                // Status / error text
                if manager.status != .activated {
                    Text(manager.status.label)
                        .font(.system(size: 11))
                        .foregroundStyle(
                            statusColor
                        )
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                        .animation(.easeInOut(duration: 0.25), value: manager.status.label)
                }

                Spacer().frame(height: 18)

                Divider().padding(.horizontal, 40)

                Spacer().frame(height: 12)

                // Links
                HStack(spacing: 16) {
                    Link("购买激活码", destination: URL(string: "https://videoloom.pages.dev")!)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.blue)
                    Text("·")
                        .foregroundStyle(.secondary)
                    Link("联系支持", destination: URL(string: "mailto:support@sshkc.top")!)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.blue)
                }

                Spacer().frame(height: 20)
            }
            .frame(width: 380)
            .fixedSize()
        .onAppear {
            rawInput = ""
        }
    }

    // MARK: - Helpers

    private var statusColor: Color {
        switch manager.status {
        case .activated: return Theme.green
        case .error, .licenseExpired: return Theme.red
        case .activating, .notActivated: return Theme.blue
        }
    }

    private func submit() {
        guard canSubmit else { return }
        // Clean then format into XXXXX-XXXXX-XXXXX-XXXXX-XXXXX (Creem API expects dashes)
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
        Task {
            await manager.activate(key: formatted)
            isActivating = false
            if manager.status == .activated {
                await MainActor.run {
                    manager.showActivation = false
                }
            }
        }
    }
}

// MARK: - Preview

#Preview {
    ActivationView()
        .frame(width: 400, height: 420)
}
