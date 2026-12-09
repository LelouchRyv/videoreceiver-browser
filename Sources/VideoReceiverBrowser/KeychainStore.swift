import Foundation
import Security

/// Minimal Keychain storage for the receiver passphrase.
/// The passphrase must never sit in UserDefaults (plaintext plist);
/// it lives in the iOS Keychain as a generic password item instead.
enum KeychainStore {
    private static let service = "studio.liugel.videoreceiverbrowser"
    private static let account = "receiver-passphrase"

    private static func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    static func loadPassphrase() -> String {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else {
            return ""
        }
        return value
    }

    static func savePassphrase(_ value: String) {
        if value.isEmpty {
            SecItemDelete(baseQuery() as CFDictionary)
            return
        }
        let data = Data(value.utf8)
        let updateStatus = SecItemUpdate(
            baseQuery() as CFDictionary,
            [kSecValueData as String: data] as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var query = baseQuery()
            query[kSecValueData as String] = data
            query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(query as CFDictionary, nil)
        }
    }

    /// One-time migration: an older build kept the passphrase in
    /// UserDefaults under "vr.passphrase". Move it to the Keychain and
    /// delete the plaintext copy.
    static func migrateLegacyUserDefaultsPassphrase() -> String {
        let keychainValue = loadPassphrase()
        if !keychainValue.isEmpty {
            UserDefaults.standard.removeObject(forKey: "vr.passphrase")
            return keychainValue
        }
        if let legacy = UserDefaults.standard.string(forKey: "vr.passphrase"),
           !legacy.isEmpty {
            savePassphrase(legacy)
            UserDefaults.standard.removeObject(forKey: "vr.passphrase")
            return legacy
        }
        return ""
    }
}
