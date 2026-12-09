import Foundation

/// Заглушка транспорта: раз в интервал бьёт GET по poll URL, растит backoff на ошибках.
/// Тело ответа пока не разбирается — это точка входа для Волны 1.
final class Poller {
    static let maxBackoff: Double = 300

    private let config: Config
    private let queue: DispatchQueue
    private var running = false
    private var failures = 0

    init(config: Config, queue: DispatchQueue) {
        self.config = config
        self.queue = queue
    }

    func start() {
        running = true
        queue.async { self.tick() }
    }

    func stop() { running = false }

    private func tick() {
        guard running else { return }
        guard let url = URL(string: config.c2URL) else {
            Log.warn("bad poll url: \(config.c2URL)")
            failures += 1
            schedule(after: backoff())
            return
        }
        let started = Date()
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = min(15, Poller.maxBackoff)
        request.setValue(config.deviceID, forHTTPHeaderField: "X-Device")
        let task = URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            guard let self = self else { return }
            self.queue.async {
                guard self.running else { return }
                if let error = error {
                    self.failures += 1
                    let next = Int(self.backoff())
                    Log.warn("poll error: \(error.localizedDescription) fail=\(self.failures) next=\(next)s")
                    self.schedule(after: Double(next))
                } else {
                    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                    let rtt = Int(Date().timeIntervalSince(started) * 1000)
                    self.failures = 0
                    Log.info("poll ok code=\(code) bytes=\(data?.count ?? 0) rtt=\(rtt)ms")
                    self.schedule(after: self.config.pollInterval)
                }
            }
        }
        task.resume()
    }

    private func schedule(after seconds: Double) {
        guard running else { return }
        queue.asyncAfter(deadline: .now() + seconds) { self.tick() }
    }

    private func backoff() -> Double {
        min(config.pollInterval * pow(2, Double(min(failures, 8))), Poller.maxBackoff)
    }
}
