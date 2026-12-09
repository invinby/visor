import Foundation
import Darwin

/// Анти-анализ: запрет attach, проверка родителя и детект инструментов анализа
/// по именам процессов. Ничего не роняет — только флаг и лог.
@_silgen_name("ptrace")
private func c_ptrace(_ request: CInt, _ pid: pid_t, _ addr: UnsafeMutableRawPointer?, _ data: CInt) -> CInt

enum AntiAnalysis {
    private static let PT_DENY_ATTACH: CInt = 31
    private static let markers = [
        "Objective-See", "Hopper", "IDA", "Ghidra", "Frida", "Wireshark", "Little Snitch",
    ]

    private(set) static var analyzer: String?

    /// PT_DENY_ATTACH: lldb не сможет прицепиться к процессу.
    static func denyAttach() {
        _ = c_ptrace(PT_DENY_ATTACH, 0, nil, 0)
    }

    /// Родитель обязан быть launchd (ppid == 1), иначе тихий выход.
    /// SYSCOPE_DEV снимает требование — для запуска из шелла.
    static func ensureLaunchedByLaunchd() {
        if ProcessInfo.processInfo.environment["SYSCOPE_DEV"] != nil { return }
        if getppid() != 1 { exit(0) }
    }

    @discardableResult
    static func reportAnalyzers() -> String? {
        guard let listing = processList()?.lowercased() else {
            analyzer = nil
            return nil
        }
        for marker in markers where listing.contains(marker.lowercased()) {
            analyzer = marker
            Log.warn("analyzer detected: \(marker)")
            return marker
        }
        analyzer = nil
        return nil
    }

    private static func processList() -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-Ao", "comm"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(data: data, encoding: .utf8)
    }
}
