import Foundation
import AppKit

/// Буфер обмена: чтение/запись строки через NSPasteboard.
enum Clipboard {
    static func run(_ request: [String: Any]) -> [String: Any] {
        guard let op = request["op"] as? String else { return ["error": "missing op"] }
        switch op {
        case "read":  return read()
        case "write": return write(request["text"] as? String ?? "")
        default:      return ["error": "unknown op: \(op)"]
        }
    }

    static func read() -> [String: Any] {
        let pasteboard = NSPasteboard.general
        guard let text = pasteboard.string(forType: .string) else {
            return ["ok": true, "empty": true]
        }
        return ["ok": true, "text": text, "length": text.count]
    }

    static func write(_ text: String) -> [String: Any] {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let ok = pasteboard.setString(text, forType: .string)
        return ok ? ["ok": true, "written": text.count] : ["error": "clipboard_write_failed"]
    }

    static func selfTest() -> [String: Any] {
        let original = NSPasteboard.general.string(forType: .string)
        _ = write("trustd-clip-\(getpid())")
        let back = read()
        if let original = original { _ = write(original) }
        return ["status": back["ok"] != nil ? "ok" : "fail"]
    }
}
