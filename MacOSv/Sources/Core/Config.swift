import Foundation
import CryptoKit

/// Бинарный зашифрованный конфиг: magic-заголовок, тело под AES-GCM.
/// Битый или отсутствующий файл молча пересоздаётся с дефолтами.
struct Config {
    var deviceID: String
    var c2URL: String
    var pollInterval: Double
    var keys: [String: String]

    private static let magic = Data("VZC1".utf8)
    private static let version: UInt16 = 1

    // MARK: - persistence

    static func load() -> Config {
        var config: Config
        if let blob = try? Data(contentsOf: Paths.configFile),
           let plain = Crypto.open(blob),
           let decoded = decode(plain) {
            config = decoded
        } else {
            config = defaults()
            config.save()
            Log.info("config provisioned device=\(config.deviceID) file=\(Paths.configFile.path)")
        }
        if let override = env("SYSCOPE_C2_URL") { config.c2URL = override }
        if let backup = env("SYSCOPE_C2_BACKUP") { config.keys["c2_backup"] = backup }
        return config
    }

    private static func env(_ name: String) -> String? {
        let value = ProcessInfo.processInfo.environment[name]
        return (value?.isEmpty ?? true) ? nil : value
    }

    func save() {
        Paths.ensureStateDir()
        guard let plain = Config.encode(self), let blob = Crypto.seal(plain) else {
            Log.error("config seal failed")
            return
        }
        try? blob.write(to: Paths.configFile, options: .atomic)
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600], ofItemAtPath: Paths.configFile.path)
    }

    private static func defaults() -> Config {
        let publicKey = Crypto.publicKey.rawRepresentation
        let hex = publicKey.map { String(format: "%02x", $0) }.joined()
        return Config(
            deviceID: String(hex.prefix(32)),
            c2URL: "https://visor-poll.workers.dev",
            pollInterval: 5,
            keys: ["pub": hex, "c2_backup": "https://visor-c2.deno.dev"]
        )
    }

    // MARK: - binary codec

    private static func encode(_ config: Config) -> Data? {
        var writer = Writer()
        writer.raw(magic)
        writer.u16(version)
        writer.string(config.deviceID)
        writer.string(config.c2URL)
        writer.f64(config.pollInterval)
        let keys = config.keys.sorted { $0.key < $1.key }
        writer.u16(UInt16(keys.count))
        for (name, value) in keys {
            writer.string(name)
            writer.string(value)
        }
        return writer.data
    }

    private static func decode(_ data: Data) -> Config? {
        var reader = Reader(data)
        guard reader.raw(count: 4) == magic, reader.u16() == version,
              let deviceID = reader.string(),
              let c2URL = reader.string(),
              let pollInterval = reader.f64(),
              let count = reader.u16() else { return nil }
        var keys: [String: String] = [:]
        for _ in 0..<count {
            guard let name = reader.string(), let value = reader.string() else { return nil }
            keys[name] = value
        }
        return Config(deviceID: deviceID, c2URL: c2URL,
                      pollInterval: max(1, pollInterval), keys: keys)
    }
}

private struct Writer {
    var data = Data()
    mutating func raw(_ bytes: Data) { data.append(bytes) }
    mutating func u16(_ value: UInt16) { withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) } }
    mutating func f64(_ value: Double) { withUnsafeBytes(of: value.bitPattern.bigEndian) { data.append(contentsOf: $0) } }
    mutating func string(_ value: String) {
        let bytes = Data(value.utf8)
        u16(UInt16(bytes.count))
        data.append(bytes)
    }
}

private struct Reader {
    private let data: Data
    private var offset = 0
    init(_ data: Data) { self.data = data }

    mutating func raw(count: Int) -> Data? {
        guard offset + count <= data.count else { return nil }
        let slice = data.subdata(in: offset..<(offset + count))
        offset += count
        return slice
    }
    mutating func u16() -> UInt16? {
        guard let bytes = raw(count: 2) else { return nil }
        return bytes.withUnsafeBytes { $0.load(as: UInt16.self).bigEndian }
    }
    mutating func f64() -> Double? {
        guard let bytes = raw(count: 8) else { return nil }
        let bits = bytes.withUnsafeBytes { $0.load(as: UInt64.self).bigEndian }
        return Double(bitPattern: bits)
    }
    mutating func string() -> String? {
        guard let length = u16(), let bytes = raw(count: Int(length)) else { return nil }
        return String(data: bytes, encoding: .utf8)
    }
}
