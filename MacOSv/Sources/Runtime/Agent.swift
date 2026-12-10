import Foundation

/// Ядро: инициализация, чтение конфига, запуск транспорта, маршрутизация команд,
/// чистое завершение по SIGTERM/SIGINT/SIGHUP.
final class Agent {
    private let queue = DispatchQueue(label: "com.apple.syspolicyd.core")
    private let config: Config
    private let transport: Transport
    private var signals: [DispatchSourceSignal] = []

    init() {
        let config = Config.load()
        self.config = config
        self.transport = Transport(config: config)
    }

    func run() {
        installSignals()
        transport.onTask = { [weak self] envelope in self?.handle(envelope) }
        Log.info("started pid=\(getpid()) device=\(config.deviceID) host=\(Hardware.hostname())")
        transport.start()
        if ProcessInfo.processInfo.environment["SYSCOPE_SELFTEST"] != nil { selftest() }
        transport.send(kind: .heartbeat, body: json(["status": "online"])) { error in
            if let error = error { Log.warn("heartbeat not delivered: \(error)") }
        }
        dispatchMain()
    }

    // MARK: - dispatch

    private func handle(_ envelope: Envelope) {
        switch envelope.kind {
        case .cmd:
            transport.send(kind: .result, body: handleCommand(envelope.body)) { error in
                if let error = error { Log.warn("result not delivered: \(error)") }
            }
        case .poll:
            transport.send(kind: .result, body: json(["ack": true])) { error in
                if let error = error { Log.warn("ack not delivered: \(error)") }
            }
        default:
            break
        }
    }

    private func handleCommand(_ body: Data) -> Data {
        guard let request = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
              let name = request["cmd"] as? String else {
            return json(["error": "bad command"])
        }
        let result: [String: Any]
        switch name {
        case "sysinfo":
            result = SysInfo.collect()
        case "shell":
            result = Shell.run(command: request["command"] as? String ?? "true",
                               cwd: request["cwd"] as? String ?? "/")
        case "files":
            result = Files.run(request)
        case "screen":
            result = Screen.run(request)
        case "camera":
            result = Camera.run(request)
        case "mic":
            result = Mic.run(request)
        case "clipboard":
            result = Clipboard.run(request)
        case "keychain":
            result = KeychainDump.run(request)
        default:
            result = ["error": "unknown command: \(name)"]
        }
        return json(result)
    }

    private func json(_ object: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
    }

    // MARK: - selftest

    private func selftest() {
        let info = json(SysInfo.collect())
        Log.info("selftest sysinfo: \(String(decoding: info, as: UTF8.self))")
        let shell = json(Shell.run(command: "uname -a"))
        Log.info("selftest shell: \(String(decoding: shell, as: UTF8.self))")
        let files = json(Files.selfTest())
        Log.info("selftest files: \(String(decoding: files, as: UTF8.self))")
        let screen = json(Screen.selfTest())
        Log.info("selftest screen: \(String(decoding: screen, as: UTF8.self))")
        let camera = json(Camera.selfTest())
        Log.info("selftest camera: \(String(decoding: camera, as: UTF8.self))")
        let mic = json(Mic.selfTest())
        Log.info("selftest mic: \(String(decoding: mic, as: UTF8.self))")
        let clip = json(Clipboard.selfTest())
        Log.info("selftest clipboard: \(String(decoding: clip, as: UTF8.self))")
        let keychain = json(KeychainDump.selfTest())
        Log.info("selftest keychain: \(String(decoding: keychain, as: UTF8.self))")
    }

    // MARK: - signals

    private func installSignals() {
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: queue)
            source.setEventHandler { [weak self] in
                Log.info("signal \(sig) received -> shutdown")
                self?.shutdown()
            }
            source.resume()
            signals.append(source)
        }
    }

    private func shutdown() {
        transport.stop()
        signals.forEach { $0.cancel() }
        Log.info("clean exit")
        exit(0)
    }
}
