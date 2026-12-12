import Foundation

/// Лог: строки идут в stderr и в Env.logFile с простой ротацией на 1 МБ.
/// Под launchd stderr уходит в /dev/null, поэтому файл — основной носитель.
enum Log {
    private static let queue = DispatchQueue(label: "com.apple.syspolicyd.log")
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
        queue.async { append(data) }
    }

    private static func append(_ data: Data) {
        Env.ensureStateDir()
        try? FileManager.default.createDirectory(at: Env.logDir, withIntermediateDirectories: true)
        rotateIfNeeded()
        if let handle = try? FileHandle(forWritingTo: Env.logFile) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: Env.logFile)
        }
    }

    private static func rotateIfNeeded() {
        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfItem(atPath: Env.logFile.path),
              let size = attrs[.size] as? Int, size > 1_048_576 else { return }
        let old = Env.logDir.appendingPathComponent("diagnostics.log.1")
        try? fm.removeItem(at: old)
        try? fm.moveItem(at: Env.logFile, to: old)
    }
}
