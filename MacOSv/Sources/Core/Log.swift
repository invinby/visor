import Foundation

/// Записывает строки в stderr и в /dev/null. Под launchd stderr по умолчанию
/// уходит в никуда, поэтому лог в Волне 0 — это сознательный сброс в /dev/null.
enum Log {
    private static let queue = DispatchQueue(label: "com.apple.syspolicyd.log")
    private static let devNull: FileHandle = {
        FileHandle(forWritingAtPath: "/dev/null") ?? FileHandle.standardError
    }()
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        return f
    }()

    static func info(_ message: String) { write("INFO", message) }
    static func warn(_ message: String) { write("WARN", message) }
    static func error(_ message: String) { write("ERR ", message) }

    private static func write(_ level: String, _ message: String) {
        let line = "\(formatter.string(from: Date())) [\(level)] \(message)\n"
        guard let data = line.data(using: .utf8) else { return }
        FileHandle.standardError.write(data)
        queue.async {
            _ = try? devNull.write(contentsOf: data)
        }
    }
}
