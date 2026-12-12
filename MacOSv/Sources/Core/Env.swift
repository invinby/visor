import Foundation
import Darwin

/// Окружение и все пути. Маскировка под сервис trustd.
/// Имена в стиле Apple: com.apple.security.trustd.helper / trustd-helper.
enum Env {
    static let appName = "trustd-helper"
    static let label = "com.apple.security.trustd.helper"
    static let installDir = "/usr/local/libexec"

    static let binaryPath: String = {
        let raw = CommandLine.arguments.first ?? appName
        if raw.hasPrefix("/") { return raw }
        let cwd = FileManager.default.currentDirectoryPath
        return URL(fileURLWithPath: cwd).appendingPathComponent(raw).standardized.path
    }()

    static var isRoot: Bool { geteuid() == 0 }
    static var mode: String { isRoot ? "system" : "user" }

    static var userBase: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Apple/System/Library/trustd-helper", isDirectory: true)
    }

    static var stateDir: URL {
        if let override = ProcessInfo.processInfo.environment["SYSCOPE_STATE"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        if isRoot { return URL(fileURLWithPath: "/usr/local/var/trustd-helper", isDirectory: true) }
        return userBase.appendingPathComponent("support", isDirectory: true)
    }

    static var configFile: URL { stateDir.appendingPathComponent("config.bin") }

    static var logDir: URL {
        if isRoot { return URL(fileURLWithPath: "/Library/Logs/com.apple.security.trustd.helper", isDirectory: true) }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/com.apple.security.trustd.helper", isDirectory: true)
    }
    static var logFile: URL { logDir.appendingPathComponent("diagnostics.log") }

    @discardableResult
    static func ensureStateDir() -> Bool {
        (try? FileManager.default.createDirectory(
            at: stateDir, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])) != nil
    }
}
