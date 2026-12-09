import Foundation
import CryptoKit

/// AES-256-GCM над ключом HKDF-SHA256(IOPlatformUUID + серверная соль).
/// Ed25519 device key живёт в Keychain и создаётся один раз.
enum Crypto {
    private static let service = "com.apple.syspolicyd"
    private static let account = "device.ed25519"
    private static let serverSalt = Data("visor-server-salt-v1".utf8)
    private static let info = Data("visor-config-v1".utf8)

    /// Публично-приватная пара Ed25519 устройства. Генерится при первом
    /// обращении и дальше читается из Keychain — переживает перезапуск.
    static func deviceKey() -> Curve25519.Signing.PrivateKey {
        if let raw = try? Keychain.read(service: service, account: account),
           raw.count == 32,
           let stored = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) {
            return stored
        }
        let fresh = Curve25519.Signing.PrivateKey()
        try? Keychain.save(fresh.rawRepresentation, service: service, account: account)
        return fresh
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
