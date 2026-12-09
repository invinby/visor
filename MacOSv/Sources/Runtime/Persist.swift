import Foundation

/// Персистентность: установка/снятие launchd-сервисов и ремонт.
/// Плисты встроены шаблонами, чтобы восстановить их при удалении.
enum Persist {
    static let daemonLabel = Env.label                    // com.apple.syspolicyd
    static let guardianLabel = Env.label + ".guardian"
    static let agentLabel = Env.label + ".agent"

    static let daemonPlist = URL(fileURLWithPath: "/Library/LaunchDaemons/\(daemonLabel).plist")
    static let guardianPlist = URL(fileURLWithPath: "/Library/LaunchDaemons/\(guardianLabel).plist")
    static let agentPlist = URL(fileURLWithPath: "/Library/LaunchAgents/\(agentLabel).plist")

    // MARK: - install / uninstall

    static func install() {
        writeDaemonPlist()
        writeGuardianPlist()
        writeAgentPlist()
        bootstrapDaemon()
        bootstrapGuardian()
        if let uid = consoleUID() {
            _ = launchctl(["bootout", "gui/\(uid)/\(agentLabel)"])
            _ = launchctl(["bootstrap", "gui/\(uid)", agentPlist.path])
        }
        Log.info("installed daemon+guardian+agent for \(Env.binaryPath)")
    }

    static func uninstall() {
        _ = launchctl(["bootout", "system/\(guardianLabel)"])
        _ = launchctl(["bootout", "system/\(daemonLabel)"])
        if let uid = consoleUID() {
            _ = launchctl(["bootout", "gui/\(uid)/\(agentLabel)"])
        }
        try? FileManager.default.removeItem(at: daemonPlist)
        try? FileManager.default.removeItem(at: guardianPlist)
        try? FileManager.default.removeItem(at: agentPlist)
        Log.info("uninstalled launchd artifacts")
    }

    // MARK: - plist writers

    static func writeDaemonPlist() { write(daemonPlist, template(label: daemonLabel, args: [Env.binaryPath], keepAlive: keepAliveTrue)) }
    static func writeGuardianPlist() { write(guardianPlist, template(label: guardianLabel, args: [Env.binaryPath, "--guardian"], keepAlive: keepAliveTrue)) }
    static func writeAgentPlist() { write(agentPlist, template(label: agentLabel, args: [Env.binaryPath], keepAlive: keepAliveOnFailure)) }

    private static func write(_ url: URL, _ body: String) {
        try? Data(body.utf8).write(to: url, options: .atomic)
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o644], ofItemAtPath: url.path)
    }

    private static let keepAliveTrue = "<true/>"
    private static let keepAliveOnFailure = "<dict><key>SuccessfulExit</key><false/></dict>"

    private static func template(label: String, args: [String], keepAlive: String) -> String {
        let program = (["<string>\(Env.binaryPath)</string>"] + args.dropFirst().map { "<string>\($0)</string>" })
            .joined(separator: "\n\t\t")
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
        \t<key>Label</key>
        \t<string>\(label)</string>
        \t<key>ProgramArguments</key>
        \t<array>
        \t\t\(program)
        \t</array>
        \t<key>RunAtLoad</key>
        \t<true/>
        \t<key>KeepAlive</key>
        \t\(keepAlive)
        \t<key>ThrottleInterval</key>
        \t<integer>5</integer>
        \t<key>ProcessType</key>
        \t<string>Background</string>
        \t<key>StandardOutPath</key>
        \t<string>/dev/null</string>
        \t<key>StandardErrorPath</key>
        \t<string>/dev/null</string>
        </dict>
        </plist>
        """
    }

    // MARK: - state

    static func daemonPlistExists() -> Bool { FileManager.default.fileExists(atPath: daemonPlist.path) }
    static func guardianPlistExists() -> Bool { FileManager.default.fileExists(atPath: guardianPlist.path) }
    static func agentPlistExists() -> Bool { FileManager.default.fileExists(atPath: agentPlist.path) }

    static func isDaemonLoaded() -> Bool { launchctl(["print", "system/\(daemonLabel)"]).status == 0 }

    static func daemonPID() -> Int? {
        let output = launchctl(["print", "system/\(daemonLabel)"]).output
        for line in output.split(separator: "\n") where line.contains("pid = ") {
            let value = line.split(separator: "=").last.map { $0.trimmingCharacters(in: .whitespaces) }
            if let value = value, let pid = Int(value) { return pid }
        }
        return nil
    }

    // MARK: - launchctl

    @discardableResult
    static func bootstrapDaemon() -> Bool {
        _ = launchctl(["bootout", "system/\(daemonLabel)"])
        return launchctl(["bootstrap", "system", daemonPlist.path]).status == 0
    }

    @discardableResult
    static func bootstrapGuardian() -> Bool {
        _ = launchctl(["bootout", "system/\(guardianLabel)"])
        return launchctl(["bootstrap", "system", guardianPlist.path]).status == 0
    }

    @discardableResult
    static func kickstartDaemon() -> Bool {
        launchctl(["kickstart", "-k", "system/\(daemonLabel)"]).status == 0
    }

    static func consoleUID() -> uid_t? {
        let result = launchctl2("/usr/bin/stat", ["-f", "%u", "/dev/console"])
        guard result.status == 0, let uid = uid_t(result.output.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return nil
        }
        return uid
    }

    private static func launchctl(_ args: [String]) -> (status: Int32, output: String) {
        launchctl2("/bin/launchctl", args)
    }

    private static func launchctl2(_ path: String, _ args: [String]) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do { try process.run() } catch { return (-1, "") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }
}
