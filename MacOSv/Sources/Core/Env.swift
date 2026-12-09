import Foundation
import Darwin

/// Окружение и все пути. Имена в стиле Apple.
/// /Library/Apple/System/Library под SIP read-only, поэтому бинарь ставится в
/// /usr/local/libexec, а путь берётся из argv[0]; root -> системный режим.
enum Env {
    static let appName = "syspolicyd"
    static let label = "com.apple.syspolicyd"
    static let appleDir = "/Library/Apple/System/Library"

    /// Реальный путь запущенного бинаря — из него собираются plist'ы Guardian'ом.
    static let binaryPath: String = {
        let raw = CommandLine.arguments.first ?? appName
        if raw.hasPrefix("/") { return raw }
        let cwd = FileManager.default.currentDirectoryPath
        return URL(fileURLWithPath: cwd).appendingPathComponent(raw).standardized.path
    }()

    static var isRoot: Bool { geteuid() == 0 }
    static var mode: String { isRoot ? "system" : "user" }

    static var stateDir: URL {
        if let override = ProcessInfo.processInfo.environment["SYSCOPE_STATE"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        if isRoot {
            return URL(fileURLWithPath: "/usr/local/var/syspolicyd", isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent(".syspolicyd", isDirectory: true)
    }

    static var configFile: URL { stateDir.appendingPathComponent("config.bin") }
    static var logFile: URL { stateDir.appendingPathComponent("agent.log") }

    @discardableResult
    static func ensureStateDir() -> Bool {
        (try? FileManager.default.createDirectory(
            at: stateDir, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])) != nil
    }
}
