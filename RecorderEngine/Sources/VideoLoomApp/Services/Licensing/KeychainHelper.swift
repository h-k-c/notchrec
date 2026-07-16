import Foundation
import Security

/// Minimal Keychain wrapper for storing license credentials.
/// Uses the Generic Password class with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`
/// so keys are only accessible when the device is unlocked and never synced via iCloud.
enum KeychainHelper {

    private static let service = "com.videoloom.app"

    // MARK: - Read

    static func read(account: String) -> String? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecMatchLimit: kSecMatchLimitOne,
            kSecReturnData: true,
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let string = String(data: data, encoding: .utf8) else {
            return nil
        }
        return string
    }

    // MARK: - Save / Update

    @discardableResult
    static func save(account: String, value: String) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }

        // Try update first, then add if it doesn't exist
        let updateQuery: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
        ]
        let updateAttrs: [CFString: Any] = [
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]

        var status = SecItemUpdate(updateQuery as CFDictionary, updateAttrs as CFDictionary)
        if status == errSecItemNotFound {
            let addQuery: [CFString: Any] = [
                kSecClass: kSecClassGenericPassword,
                kSecAttrService: service,
                kSecAttrAccount: account,
                kSecValueData: data,
                kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            ]
            status = SecItemAdd(addQuery as CFDictionary, nil)
        }

        return status == errSecSuccess
    }

    // MARK: - Delete

    @discardableResult
    static func delete(account: String) -> Bool {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    // MARK: - Convenience

    /// Read a Date stored as ISO 8601 string.
    static func readDate(account: String) -> Date? {
        guard let raw = read(account: account) else { return nil }
        return ISO8601DateFormatter().date(from: raw)
    }

    /// Save a Date as ISO 8601 string.
    @discardableResult
    static func saveDate(account: String, date: Date) -> Bool {
        let raw = ISO8601DateFormatter().string(from: date)
        return save(account: account, value: raw)
    }
}
