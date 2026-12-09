import Foundation

/// Пакет C2. Компактная бинарная сериализация: magic-заголовок и далее каждое
/// поле как 4-байтовый BE-префикс длины + байты. Подпись Ed25519 вынесена в
/// конец и покрывает всё, что до неё.
struct Envelope {
    enum Kind: UInt8 {
        case poll = 1
        case result = 2
        case heartbeat = 3
        case error = 4
        case cmd = 5
    }

    static let magic = Data("VZP1".utf8)
    static let nonceSize = 16
    static let signatureSize = 64
    static let maxField = 16 * 1024 * 1024

    var taskID: UUID
    var kind: Kind
    var body: Data
    var nonce: Data
    var ts: UInt64
    var sig: Data

    init(taskID: UUID, kind: Kind, body: Data, nonce: Data, ts: UInt64, sig: Data) {
        self.taskID = taskID
        self.kind = kind
        self.body = body
        self.nonce = nonce
        self.ts = ts
        self.sig = sig
    }

    /// Регион, который подписывается и проверяется: magic + все поля без sig.
    func signedRegion() -> Data {
        var out = Envelope.magic
        out.append(Envelope.field(uuidBytes(taskID)))
        out.append(Envelope.field(Data([kind.rawValue])))
        out.append(Envelope.field(body))
        out.append(Envelope.field(nonce))
        out.append(Envelope.field(uint64Bytes(ts)))
        return out
    }

    func serialized() -> Data {
        var out = signedRegion()
        out.append(Envelope.field(sig))
        return out
    }

    static func decode(_ data: Data) throws -> Envelope {
        var cursor = Cursor(data)
        guard try cursor.take(4) == magic else { throw ProtocolError.badMagic }
        let idBytes = try cursor.field()
        guard idBytes.count == 16 else { throw ProtocolError.badShape("task_id") }
        let kindBytes = try cursor.field()
        guard kindBytes.count == 1, let kind = Kind(rawValue: kindBytes[0]) else {
            throw ProtocolError.badKind
        }
        let body = try cursor.field()
        let nonce = try cursor.field()
        guard nonce.count == nonceSize else { throw ProtocolError.badShape("nonce") }
        let tsBytes = try cursor.field()
        guard tsBytes.count == 8 else { throw ProtocolError.badShape("ts") }
        let sig = try cursor.field()
        guard sig.count == signatureSize else { throw ProtocolError.badShape("sig") }
        guard cursor.atEnd else { throw ProtocolError.trailingBytes }
        return Envelope(
            taskID: uuid(from: idBytes),
            kind: kind,
            body: body,
            nonce: nonce,
            ts: uint64(from: tsBytes),
            sig: sig
        )
    }

    // MARK: - helpers

    private static func field(_ bytes: Data) -> Data {
        var out = Data(capacity: bytes.count + 4)
        var length = UInt32(bytes.count).bigEndian
        withUnsafeBytes(of: &length) { out.append(contentsOf: $0) }
        out.append(bytes)
        return out
    }

    private func uuidBytes(_ uuid: UUID) -> Data {
        withUnsafeBytes(of: uuid.uuid) { Data($0) }
    }

    private func uint64Bytes(_ value: UInt64) -> Data {
        withUnsafeBytes(of: value.bigEndian) { Data($0) }
    }

    private static func uuid(from data: Data) -> UUID {
        let bytes = [UInt8](data)
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5],
                           bytes[6], bytes[7], bytes[8], bytes[9], bytes[10], bytes[11],
                           bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    private static func uint64(from data: Data) -> UInt64 {
        data.withUnsafeBytes { $0.load(as: UInt64.self).bigEndian }
    }
}

private struct Cursor {
    private let data: Data
    private var offset = 0
    init(_ data: Data) { self.data = data }

    var atEnd: Bool { offset == data.count }

    mutating func take(_ count: Int) throws -> Data {
        guard count >= 0, offset + count <= data.count else { throw ProtocolError.truncated }
        let slice = data.subdata(in: offset..<(offset + count))
        offset += count
        return slice
    }

    mutating func field() throws -> Data {
        let prefix = try take(4)
        let length = Int(prefix.withUnsafeBytes { $0.load(as: UInt32.self).bigEndian })
        guard length <= Envelope.maxField else { throw ProtocolError.badLength }
        return try take(length)
    }
}
