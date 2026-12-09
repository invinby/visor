import Foundation
import Security

enum KeychainError: Error {
    case notFound
    case status(OSStatus)
    case invalidData
}

/// Обёртка над keychain. Использует legacy SecKeychain* API, т.к. SecItemAdd
/// игнорирует kSecUseKeychain. root пишет в System.keychain (доступен без
/// юзерской сессии -> мгновенно), юзер физически может писать только в login.
/// Чтение — System, затем login; миграция при смене режима.
enum Keychain {
    private static let systemPath = "/Library/Keychains/System.keychain"

    private static func systemKeychain() -> SecKeychain? {
        var keychain: SecKeychain?
        guard SecKeychainOpen(systemPath, &keychain) == errSecSuccess else { return nil }
        return keychain
    }

    // MARK: - public

    static func loadOrCreate(service: String, account: String, make: () -> Data) throws -> Data {
        do {
            let existing = try read(service: service, account: account)
            Log.info("keychain: key read")
            return existing
        } catch {
            Log.warn("keychain: read failed (\(error))")
        }
        Log.warn("keychain: key missing, generating")
        let fresh = make()
        try save(fresh, service: service, account: account)
        return fresh
    }

    static func save(_ data: Data, service: String, account: String) throws {
        if let keychain = systemKeychain(), (try? save(data, service: service, account: account, keychain: keychain)) != nil {
            Log.info("keychain: saved to System")
            return
        }
        Log.info("keychain: saved to login")
        try save(data, service: service, account: account, keychain: nil)
    }

    static func read(service: String, account: String) throws -> Data {
        if let keychain = systemKeychain(), let data = try? read(service: service, account: account, keychain: keychain) {
            return data
        }
        return try read(service: service, account: account, keychain: nil)
    }

    static func delete(service: String, account: String) throws {
        if let keychain = systemKeychain() {
            try? delete(service: service, account: account, keychain: keychain)
        }
        try delete(service: service, account: account, keychain: nil)
    }

    // MARK: - core

    private static func save(_ data: Data, service: String, account: String, keychain: SecKeychain?) throws {
        try? delete(service: service, account: account, keychain: keychain)
        var item: SecKeychainItem?
        let status = data.withUnsafeBytes { raw -> OSStatus in
            SecKeychainAddGenericPassword(
                keychain,
                UInt32(service.utf8.count), service,
                UInt32(account.utf8.count), account,
                UInt32(data.count), raw.baseAddress!,
                &item
            )
        }
        guard status == errSecSuccess else { throw KeychainError.status(status) }
    }

    private static func read(service: String, account: String, keychain: SecKeychain?) throws -> Data {
        var length: UInt32 = 0
        var pointer: UnsafeMutableRawPointer?
        var item: SecKeychainItem?
        let status = SecKeychainFindGenericPassword(
            keychain,
            UInt32(service.utf8.count), service,
            UInt32(account.utf8.count), account,
            &length, &pointer, &item
        )
        if status == errSecItemNotFound { throw KeychainError.notFound }
        guard status == errSecSuccess, let pointer = pointer else { throw KeychainError.status(status) }
        let data = Data(bytes: pointer, count: Int(length))
        SecKeychainItemFreeContent(nil, pointer)
        return data
    }

    private static func delete(service: String, account: String, keychain: SecKeychain?) throws {
        var item: SecKeychainItem?
        let status = SecKeychainFindGenericPassword(
            keychain,
            UInt32(service.utf8.count), service,
            UInt32(account.utf8.count), account,
            nil, nil, &item
        )
        if status == errSecItemNotFound { throw KeychainError.notFound }
        guard status == errSecSuccess, let item = item else { throw KeychainError.status(status) }
        let removed = SecKeychainItemDelete(item)
        guard removed == errSecSuccess else { throw KeychainError.status(removed) }
    }
}
