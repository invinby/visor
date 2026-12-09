import Foundation

/// Ядро Волны 0: инициализация, чтение конфига, запуск заглушки поллинга,
/// чистое завершение по SIGTERM/SIGINT/SIGHUP.
final class Agent {
    private let queue = DispatchQueue(label: "com.apple.syspolicyd.core")
    private let config: Config
    private let poller: Poller
    private var signals: [DispatchSourceSignal] = []

    init() {
        let config = Config.load()
        self.config = config
        self.poller = Poller(config: config, queue: queue)
    }

    func run() {
        installSignals()
        Log.info("started pid=\(getpid()) device=\(config.deviceID) host=\(Hardware.hostname())")
        Log.info("poll url=\(config.c2URL) every=\(config.pollInterval)s backoffMax=\(Poller.maxBackoff)s")
        poller.start()
        dispatchMain()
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
        poller.stop()
        signals.forEach { $0.cancel() }
        Log.info("clean exit")
        exit(0)
    }
}
