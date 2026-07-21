import AppKit
import Combine
import Foundation

// MARK: - API Key Obfuscation
//
// To generate the obfuscated bytes for a new API key:
//   let key = "creem_test_xxxxxxxxxxxxx"
//   let mask = "VideoLoomSalt42"
//   let bytes = zip(key.utf8, (mask.utf8 + repeatElement(UInt8(0x5A), count: max(0, key.utf8.count - mask.utf8.count)))).map(^)
//   print(bytes)  // → copy into ApiKey.obfuscated below

private enum ApiKey {
    private static let obfuscated: [UInt8] = [
        53, 27, 1, 0, 2, 19, 27, 10, 30, 39, 62, 89, 66, 94, 112, 17, 108,
        109, 59, 41, 45, 45, 108, 59, 28, 8, 44, 47, 27, 22, 110, 17, 24,
    ]
    private static let mask: [UInt8] = Array("VideoLoomSalt42".utf8)

    /// Reconstructed Creem API key.
    static var value: String {
        let padded = mask + [UInt8](repeating: 0x5A, count: max(0, obfuscated.count - mask.count))
        let decoded = zip(obfuscated, padded).map(^)
        return String(bytes: decoded, encoding: .utf8) ?? ""
    }
}

// MARK: - Configuration

private enum LicenseConfig {
    /// Change to "https://api.creem.io" for production.
    static let apiBaseURL = "https://test-api.creem.io"

    /// Offline grace: if validation fails (network error), how many days
    /// we trust the cached result before requiring revalidation.
    static let offlineGraceDays = 3

    /// Keychain account names.
    static let keychainLicenseKey = "license_key"
    static let keychainInstanceID = "instance_id"
    static let keychainExpiresAt = "expires_at"
    static let keychainLastValidated = "last_validated_at"
}

// MARK: - License Status

enum LicenseStatus: Equatable {
    case notActivated
    case activating
    case activated
    case licenseExpired
    case error(String)

    var label: String {
        switch self {
        case .notActivated:
            return L.licenseNotActivated
        case .activating:
            return L.licenseActivating
        case .activated:
            return L.licenseActivated
        case .licenseExpired:
            return L.licenseExpired
        case .error(let msg):
            return msg
        }
    }
}

// MARK: - API Response Types

private struct LicenseEntity: Decodable {
    let id: String?
    let status: String?
    let key: String?
    let activation: Int?
    let activation_limit: Int?
    let expires_at: String?
    let instance: Instance?

    struct Instance: Decodable {
        let id: String?
        let name: String?
        let status: String?
    }
}

private struct CreemError: Decodable {
    let error: String?
    let message: String?
}

// MARK: - License Manager

@MainActor
final class LicenseManager: ObservableObject {

    static let shared = LicenseManager()

    // MARK: - Published

    @Published var status: LicenseStatus = .notActivated

    /// When true, AppDelegate shows the activation window.
    @Published var showActivation = false

    // MARK: - Computed

    /// `true` only when license is active.
    var isUnlocked: Bool {
        status == .activated
    }

    // MARK: - Lifecycle

    private init() {}

    /// Called once at startup. If cached credentials exist → activated; else → show window.
    func checkAccess() {
        if let licenseKey = KeychainHelper.read(account: LicenseConfig.keychainLicenseKey),
           let instanceID = KeychainHelper.read(account: LicenseConfig.keychainInstanceID) {
            status = .activated
            showActivation = false
            // Background re-validate
            Task { await validateAsync(licenseKey: licenseKey, instanceID: instanceID) }
        } else {
            status = .notActivated
            showActivation = true
        }
    }

    // MARK: - Activate

    func activate(key: String) async {
        status = .activating
        showActivation = true

        let instanceName = Host.current().localizedName ?? "Mac"
        let body: [String: String] = [
            "key": key,
            "instance_name": instanceName,
        ]

        do {
            let data = try await creemPost(path: "licenses/activate", body: body)
            let resp = try JSONDecoder().decode(LicenseEntity.self, from: data)

            guard resp.status == "active", let instanceID = resp.instance?.id else {
                handleCreemError(data: data, fallback: L.licenseActivationFailedCheckKey)
                return
            }

            KeychainHelper.save(account: LicenseConfig.keychainLicenseKey, value: key)
            KeychainHelper.save(account: LicenseConfig.keychainInstanceID, value: instanceID)
            KeychainHelper.saveDate(account: LicenseConfig.keychainLastValidated, date: Date())
            if let expires = resp.expires_at {
                KeychainHelper.save(account: LicenseConfig.keychainExpiresAt, value: expires)
            }

            status = .activated
            // Keep window open — ActivationView shows success state with "Enter" button.

        } catch let error as URLError {
            status = .error(L.licenseCannotConnectServer)
            showActivation = true
            _ = error
        } catch {
            status = .error(L.licenseActivationFailed(error.localizedDescription))
            showActivation = true
        }
    }

    // MARK: - Validate (background)

    private func validateAsync(licenseKey: String, instanceID: String) async {
        let body: [String: String] = [
            "key": licenseKey,
            "instance_id": instanceID,
        ]

        do {
            let data = try await creemPost(path: "licenses/validate", body: body)
            let resp = try JSONDecoder().decode(LicenseEntity.self, from: data)

            if resp.status == "active" {
                KeychainHelper.saveDate(account: LicenseConfig.keychainLastValidated, date: Date())
                if let expires = resp.expires_at {
                    KeychainHelper.save(account: LicenseConfig.keychainExpiresAt, value: expires)
                }
                await MainActor.run {
                    status = .activated
                    showActivation = false
                }
            } else if resp.status == "expired" || resp.status == "disabled" {
                await MainActor.run {
                    status = .licenseExpired
                    showActivation = true
                }
            }
        } catch is URLError {
            await handleOfflineGrace()
        } catch {
            await handleOfflineGrace()
        }
    }

    private func handleOfflineGrace() async {
        guard let lastValidated = KeychainHelper.readDate(account: LicenseConfig.keychainLastValidated) else {
            await MainActor.run {
                status = .error(L.licenseNeedInternet)
                showActivation = true
            }
            return
        }

        let graceSeconds = Double(LicenseConfig.offlineGraceDays * 24 * 3600)
        if Date().timeIntervalSince(lastValidated) > graceSeconds {
            await MainActor.run {
                status = .error(L.licenseVerificationExpired)
                showActivation = true
            }
        }
    }

    // MARK: - Networking

    private func creemPost(path: String, body: [String: String]) async throws -> Data {
        let url = URL(string: "\(LicenseConfig.apiBaseURL)/v1/\(path)")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(ApiKey.value, forHTTPHeaderField: "x-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)

        guard response is HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }

        return data
    }

    private func handleCreemError(data: Data, fallback: String) {
        if let err = try? JSONDecoder().decode(CreemError.self, from: data) {
            status = .error(err.message ?? err.error ?? fallback)
        } else {
            status = .error(fallback)
        }
        showActivation = true
    }
}
