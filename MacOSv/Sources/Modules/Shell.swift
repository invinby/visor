import Foundation
import Darwin

/// Запуск команды через posix_spawn: /bin/zsh -lc, cwd по умолчанию /,
/// таймаут 30 с с kill, stdout+stderr в один поток, обрезка до 64 КБ.
enum Shell {
    static let limit = 64 * 1024
    static let timeout: TimeInterval = 30

    static func run(command: String, cwd: String = "/") -> [String: Any] {
        var pipeFDs: [Int32] = [0, 0]
        guard pipe(&pipeFDs) == 0 else { return ["code": -1, "output": "", "error": "pipe failed"] }

        var fileActions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&fileActions)
        posix_spawn_file_actions_adddup2(&fileActions, pipeFDs[1], 1)
        posix_spawn_file_actions_adddup2(&fileActions, pipeFDs[1], 2)
        posix_spawn_file_actions_addclose(&fileActions, pipeFDs[0])
        if FileManager.default.fileExists(atPath: cwd) {
            posix_spawn_file_actions_addchdir_np(&fileActions, cwd)
        }

        var arguments: [UnsafeMutablePointer<CChar>?] = ["/bin/zsh", "-lc", command].map { strdup($0) }
        arguments.append(nil)

        var pid: pid_t = 0
        let spawned = posix_spawn(&pid, "/bin/zsh", &fileActions, nil, &arguments, environ)
        posix_spawn_file_actions_destroy(&fileActions)
        for argument in arguments where argument != nil { free(argument) }
        guard spawned == 0 else {
            close(pipeFDs[0]); close(pipeFDs[1])
            return ["code": -1, "output": "", "error": "spawn failed: \(spawned)"]
        }

        close(pipeFDs[1])
        let captured = capture(fd: pipeFDs[0], pid: pid)
        close(pipeFDs[0])

        var status: Int32 = 0
        waitpid(pid, &status, 0)
        let code = exitCode(status)

        var result: [String: Any] = ["code": code, "output": captured.text]
        if captured.truncated { result["truncated"] = true }
        if captured.timedOut { result["timeout"] = true }
        return result
    }

    private static func capture(fd: Int32, pid: pid_t) -> (text: String, truncated: Bool, timedOut: Bool) {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        let deadline = Date().addingTimeInterval(timeout)
        var timedOut = false

        while true {
            var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let remaining = deadline.timeIntervalSinceNow
            let waitMS = remaining > 0 ? Int32(remaining * 1000) : 0
            let ready = poll(&descriptor, 1, waitMS)

            if ready == 0 {
                if timedOut { break }
                timedOut = true
                kill(pid, SIGKILL)
                continue
            }
            if ready < 0 { break }

            if (descriptor.revents & Int16(POLLIN)) != 0 {
                let count = read(fd, &buffer, buffer.count)
                if count > 0 {
                    data.append(contentsOf: buffer[0..<count])
                    if data.count >= limit { break }
                } else {
                    break
                }
            }
            if (descriptor.revents & Int16(POLLHUP)) != 0 {
                let count = read(fd, &buffer, buffer.count)
                if count > 0 { data.append(contentsOf: buffer[0..<count]) } else { break }
                if data.count >= limit { break }
            }
        }

        let truncated = data.count > limit
        let trimmed = truncated ? data.prefix(limit) : data
        return (String(decoding: trimmed, as: UTF8.self), truncated, timedOut)
    }

    private static func exitCode(_ status: Int32) -> Int32 {
        if (status & 0x7F) == 0 { return (status >> 8) & 0xFF }
        return -(status & 0x7F)
    }
}
