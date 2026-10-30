import Foundation
import Security

/// Köprü anahtarını kullanıcının login keychain'inde tutar (kSecClassGenericPassword).
/// UserDefaults'taki düz metin kayda göre daha dar bir sınır: anahtarı okumak artık
/// işletim düzeyinde bir onay (keychain ACL) gerektirir. Uygulama anahtarı açılışta
/// bir kez okur, döndürme/kaydetmede yazar; istek başına SecItem çağrısı olmasın
/// diye AppSettings bellek-içi önbellek tutar.
enum BridgeTokenStore {
    private static let service = "tr.ademyuce.idownloadmanager"
    private static let account = "bridge"

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    static func load() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data,
              let token = String(data: data, encoding: .utf8), !token.isEmpty else { return nil }
        return token
    }

    static func save(_ token: String) {
        let data = Data(token.utf8)
        let status = SecItemUpdate(baseQuery as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        guard status == errSecItemNotFound else { return }
        var add = baseQuery
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
}
