import Foundation
import Darwin

/// Окружение и все пути. Имена в стиле Apple, база — /Library/Apple/System/Library.
/// root -> системный режим, иначе юзерский (с записью в Application Support).
enum Env {
    static let appName = "syspolicyd"
    static let label = "com.apple.syspolicyd"
    static let installDir = "/Library/Apple/System/Library"

    static var binaryPath: String { installDir + "/" + appName }
    static var isRoot: Bool { geteuid() == 0 }
    static var mode: String { isRoot ? "system" : "user" }

    static var stateDir: URL {
        if let override = ProcessInfo.processInfo.environment["SYSCOPE_STATE"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        if isRoot {
            return URL(fileURLWithPath: installDir).appendingPathComponent(".syspolicyd", isDirectory: true)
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
