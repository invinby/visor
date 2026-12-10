import Foundation
import Security

/// Дамп ключницы текущего юзера: перечисление generic/internet паролей через
/// SecItemCopyMatching. Значения показываются усечённо.
enum KeychainDump {
    static func run(_ request: [String: Any]) -> [String: Any] {
        let op = request["op"] as? String ?? "dump"
        guard op == "dump" else { return ["error": "unknown op: \(op)"] }
        let withValues = request["values"] as? Bool ?? true
        return dump(withValues: withValues)
    }

    static func dump(withValues: Bool) -> [String: Any] {
        var items: [[String: Any]] = []
        for (cls, label) in [(kSecClassGenericPassword, "generic"), (kSecClassInternetPassword, "internet")] {
            var query: [String: Any] = [
                kSecClass as String: cls,
                kSecMatchLimit as String: kSecMatchLimitAll,
                kSecReturnAttributes as String: true,
            ]
            if withValues { query[kSecReturnData as String] = true }
            var result: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &result)
            guard status == errSecSuccess, let found = result as? [[String: Any]] else { continue }
            for item in found {
                var entry: [String: Any] = ["class": label]
                if let service = item[kSecAttrService as String] as? String { entry["service"] = service }
                if let account = item[kSecAttrAccount as String] as? String { entry["account"] = account }
                if let server = item[kSecAttrServer as String] as? String { entry["server"] = server }
                if withValues, let data = item[kSecValueData as String] as? Data {
                    entry["value"] = preview(data)
                }
                items.append(entry)
            }
        }
        return ["ok": true, "count": items.count, "items": items]
    }

    /// Усечённый вид: печатный UTF-8 -> первые 12 символов, иначе hex первых 6 байт.
    private static func preview(_ data: Data) -> String {
        if let text = String(data: data, encoding: .utf8),
           text.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value < 0x7F }) {
            return String(text.prefix(12))
        }
        return data.prefix(6).map { String(format: "%02x", $0) }.joined()
    }

    static func selfTest() -> [String: Any] {
        let result = dump(withValues: false)
        return ["status": "ok", "count": result["count"] ?? 0]
    }
}
