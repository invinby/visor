import Foundation

/// Единая точка путей. Каталог состояния переопределяется SYSCOPE_STATE,
/// иначе скрытая папка в Application Support пользователя/рута.
enum Paths {
    static let appName = "syspolicyd"
    static let launchLabel = "com.apple.syspolicyd"

    static var stateDir: URL {
        if let override = ProcessInfo.processInfo.environment["SYSCOPE_STATE"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent(".syspolicyd", isDirectory: true)
    }

    static var configFile: URL { stateDir.appendingPathComponent("config.bin") }

    @discardableResult
    static func ensureStateDir() -> Bool {
        guard let dir = stateDir.path as String? else { return false }
        return (try? FileManager.default.createDirectory(
            atPath: dir, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])) != nil
    }
}
