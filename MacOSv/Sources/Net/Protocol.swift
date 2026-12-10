import Foundation
import CryptoKit
import Security

/// Ошибки разбора и валидации пакета. Никогда не крашимся — только throws.
enum ProtocolError: Error, Equatable {
    case badMagic
    case truncated
    case badLength
    case badShape(String)
    case badKind
    case trailingBytes
    case badSignature
    case expired
    case replayed
}

/// Протокол C2: сборка, подпись, разбор, проверка подписи/времени и анти-replay.
enum Protocol {
    static let window: UInt64 = 120
    static let replay = ReplayCache(ttl: window)

    static func build(kind: Envelope.Kind, body: Data, taskID: UUID = UUID()) -> Data {
        let envelope = Envelope(
            taskID: taskID,
            kind: kind,
            body: body,
            nonce: randomBytes(Envelope.nonceSize),
            ts: now(),
            sig: Data()
        )
        let signature = try! SigningKey.privateKey.signature(for: envelope.signedRegion())
        var signed = envelope
        signed.sig = Data(signature)
        return signed.serialized()
    }

    static func parse(_ data: Data) throws -> Envelope {
        let envelope = try Envelope.decode(data)
        guard SigningKey.serverPublic.isValidSignature(envelope.sig, for: envelope.signedRegion()) else {
            throw ProtocolError.badSignature
        }
        let current = now()
        let delta = current >= envelope.ts ? current - envelope.ts : envelope.ts - current
        guard delta <= window else { throw ProtocolError.expired }
        guard replay.check(envelope.nonce, now: current) else { throw ProtocolError.replayed }
        return envelope
    }

    static func now() -> UInt64 {
        UInt64(Date().timeIntervalSince1970)
    }

    private static func randomBytes(_ count: Int) -> Data {
        var bytes = Data(count: count)
        bytes.withUnsafeMutableBytes { raw in
            if let base = raw.baseAddress {
                _ = SecRandomCopyBytes(kSecRandomDefault, count, base)
            }
        }
        return bytes
    }
}

/// Кэш nonce на окно в 120 с. Повтор в пределах окна режется. Потокобезопасен.
final class ReplayCache {
    private let ttl: UInt64
    private let lock = NSLock()
    private var seen: [String: UInt64] = [:]

    init(ttl: UInt64) { self.ttl = ttl }

    /// true — nonce свежий и зафиксирован, false — повтор.
    @discardableResult
    func check(_ nonce: Data, now: UInt64) -> Bool {
        let key = nonce.base64EncodedString()
        lock.lock()
        defer { lock.unlock() }
        if let expiry = seen[key], expiry > now { return false }
        if seen.count > 4096 { evict(now: now) }
        seen[key] = now &+ ttl
        return true
    }

    private func evict(now: UInt64) {
        seen = seen.filter { $0.value > now }
    }
}

/// Ключ Ed25519 из Core/Crypto: создаётся один раз и живёт в Keychain.
enum SigningKey {
    static let privateKey = Crypto.deviceKey()
    static var publicKey: Curve25519.Signing.PublicKey { privateKey.publicKey }

    /// Публичный ключ сервера (бот подписывает им каждый приказ).
    static let serverPublic: Curve25519.Signing.PublicKey = {
        let hex = "a5478db56a581c26c6c63e0222841f934f5228c5d7b568a681d77abc3e84adcd"
        var bytes = [UInt8]()
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            bytes.append(UInt8(hex[index..<next], radix: 16) ?? 0)
            index = next
        }
        return try! Curve25519.Signing.PublicKey(rawRepresentation: bytes)
    }()
}
