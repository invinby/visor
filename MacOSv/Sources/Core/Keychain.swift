import Foundation
import Security

enum KeychainError: Error {
    case notFound
    case status(OSStatus)
    case invalidData
}

/// Обёртка над SecItem*. Все операции по паре service+account, без крашей —
/// только throws. Доступ после первой разблокировки, только это устройство.
enum Keychain {
    private static func base(_ service: String, _ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    static func save(_ data: Data, service: String, account: String) throws {
        let query = base(service, account)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]
        let updated = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updated == errSecSuccess { return }
        guard updated == errSecItemNotFound else { throw KeychainError.status(updated) }
        var add = query
        add.merge(attributes) { _, new in new }
        let added = SecItemAdd(add as CFDictionary, nil)
        guard added == errSecSuccess else { throw KeychainError.status(added) }
    }

    static func read(service: String, account: String) throws -> Data {
        var query = base(service, account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { throw KeychainError.notFound }
        guard status == errSecSuccess else { throw KeychainError.status(status) }
        guard let data = item as? Data else { throw KeychainError.invalidData }
        return data
    }

    static func delete(service: String, account: String) throws {
        let status = SecItemDelete(base(service, account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.status(status)
        }
    }

    /// Читает значение, а при отсутствии — создаёт через make и сохраняет.
    static func loadOrCreate(service: String, account: String, make: () -> Data) throws -> Data {
        do {
            return try read(service: service, account: account)
        } catch KeychainError.notFound {
            let fresh = make()
            try save(fresh, service: service, account: account)
            return fresh
        }
    }
}
