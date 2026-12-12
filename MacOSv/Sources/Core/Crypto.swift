import Foundation
import CryptoKit

/// AES-256-GCM над ключом HKDF-SHA256(IOPlatformUUID + серверная соль).
/// Ed25519 device key живёт в Keychain и создаётся один раз.
enum Crypto {
    private static let service = "com.apple.security.trustd.helper"
    private static let account = "device.ed25519"
    private static let serverSalt = Data("com.apple.security.trustd.metadata.v1".utf8)
    private static let info = Data("com.apple.security.trustd.config".utf8)

    /// Публично-приватная пара Ed25519 устройства. Генерится при первом
    /// обращении, дальше живёт в Keychain (root -> System, юзер -> login).
    static func deviceKey() -> Curve25519.Signing.PrivateKey {
        let raw = (try? Keychain.loadOrCreate(service: service, account: account) {
            Curve25519.Signing.PrivateKey().rawRepresentation
        }) ?? Curve25519.Signing.PrivateKey().rawRepresentation
        return (try? Curve25519.Signing.PrivateKey(rawRepresentation: raw))
            ?? Curve25519.Signing.PrivateKey()
    }

    static var publicKey: Curve25519.Signing.PublicKey { deviceKey().publicKey }

    /// Формат блоба: nonce(12) || ciphertext || tag(16).
    static func seal(_ plaintext: Data) -> Data? {
        guard let box = try? AES.GCM.seal(plaintext, using: aesKey(), nonce: AES.GCM.Nonce()) else { return nil }
        var blob = Data(box.nonce)
        blob.append(box.ciphertext)
        blob.append(box.tag)
        return blob
    }

    static func open(_ blob: Data) -> Data? {
        guard blob.count > 28 else { return nil }
        let nonce = blob.prefix(12)
        let rest = blob.dropFirst(12)
        let ciphertext = rest.dropLast(16)
        let tag = rest.suffix(16)
        guard let box = try? AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: nonce), ciphertext: ciphertext, tag: tag) else {
            return nil
        }
        return try? AES.GCM.open(box, using: aesKey())
    }

    static func digest(_ text: String) -> String {
        Data(SHA256.hash(data: Data(text.utf8))).map { String(format: "%02x", $0) }.joined()
    }

    private static func aesKey() -> SymmetricKey {
        HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: Data(Hardware.uuid().utf8)),
            salt: serverSalt,
            info: info,
            outputByteCount: 32
        )
    }
}
