import Foundation

/// Guardian: тот же бинарь с флагом --guardian. Каждые 5 с проверяет демона,
/// поднимает его после падения, переустанавливает пропавший plist.
/// Сам держится на KeepAlive в своём plist.
final class Guardian {
    private let queue = DispatchQueue(label: "com.apple.syspolicyd.guardian")
    private var timer: DispatchSourceTimer?
    private var signals: [DispatchSourceSignal] = []

    func run() {
        installSignals()
        Log.info("guardian start pid=\(getpid())")
        let source = DispatchSource.makeTimerSource(queue: queue)
        source.schedule(deadline: .now(), repeating: 5)
        source.setEventHandler { self.tick() }
        source.resume()
        timer = source
        dispatchMain()
    }

    private func tick() {
        if !Persist.daemonPlistExists() {
            Persist.writeDaemonPlist()
            Persist.bootstrapDaemon()
            Log.warn("guardian: daemon plist restored")
        } else if !Persist.isDaemonLoaded() {
            Persist.bootstrapDaemon()
            Log.warn("guardian: daemon re-bootstrapped")
        } else if Persist.daemonPID() == nil {
            Persist.kickstartDaemon()
            Log.warn("guardian: daemon kickstarted")
        }

        if !Persist.guardianPlistExists() {
            Persist.writeGuardianPlist()
            Persist.bootstrapGuardian()
            Log.warn("guardian: self plist restored")
        }
        if !Persist.agentPlistExists() {
            Persist.writeAgentPlist()
            Log.warn("guardian: agent plist restored")
        }
    }

    private func installSignals() {
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: queue)
            source.setEventHandler {
                Log.info("guardian signal \(sig) -> shutdown")
                exit(0)
            }
            source.resume()
            signals.append(source)
        }
    }
}
