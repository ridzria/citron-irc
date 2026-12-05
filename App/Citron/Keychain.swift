import Foundation
import Security

/// Passwords in the user's login Keychain (generic passwords under the
/// "Citron IRC" service). Nothing is ever written to UserDefaults or disk.
enum Keychain {
    private static let service = "io.github.ridzria.citron"

    static func password(for account: String) -> String? {
        var query = baseQuery(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Saves a password; nil or empty deletes it.
    static func setPassword(_ password: String?, for account: String) {
        SecItemDelete(baseQuery(account) as CFDictionary)
        guard let password, !password.isEmpty else { return }
        var item = baseQuery(account)
        item[kSecValueData as String] = Data(password.utf8)
        item[kSecAttrLabel as String] = "Citron IRC"
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(item as CFDictionary, nil)
    }

    private static func baseQuery(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}
