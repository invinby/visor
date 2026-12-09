import Foundation

/// Ядро: инициализация, чтение конфига, запуск транспорта, чистое завершение
/// по SIGTERM/SIGINT/SIGHUP.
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
        transport.onTask = { [weak self] envelope in
            Log.info("task kind=\(envelope.kind) id=\(envelope.taskID) bytes=\(envelope.body.count)")
            self?.dispatch(envelope)
        }
        Log.info("started pid=\(getpid()) device=\(config.deviceID) host=\(Hardware.hostname())")
        transport.start()
        transport.send(kind: .heartbeat, body: Data("online".utf8)) { error in
            if let error = error { Log.warn("heartbeat not delivered: \(error)") }
        }
        dispatchMain()
    }

    /// Точка входа для Волны 1: пока только подтверждение приёма.
    private func dispatch(_ envelope: Envelope) {
        if envelope.kind == .poll {
            transport.send(kind: .result, body: Data("ack".utf8)) { error in
                if let error = error { Log.warn("ack not delivered: \(error)") }
            }
        }
    }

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
