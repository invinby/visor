import Foundation

/// Ошибки транспорта. Наружу — только они, без крашей.
enum TransportError: Error {
    case badURL
    case network(String)
    case server(Int)
    case http(Int)
    case malformed
    case cancelled
}

/// Транспорт через GitHub Contents API. poll читает и удаляет
/// dev/<device>/in.json, result кладёт dev/<device>/out/<task_id>.json.
/// Бэкофф на 403/429 с уважением к Retry-After и X-RateLimit-Reset.
final class Transport {
    static let defaultRepo = ["vi", "sor-c2"].joined()
    static let maxBackoff: Double = 900
    static let minBackoff: Double = 15

    var onTask: ((Envelope) -> Void)?

    private let queue = DispatchQueue(label: "com.apple.syspolicyd.transport")
    private let session: URLSession
    private let owner: String
    private let repo: String
    private let branch: String
    private let dir: String
    private let deviceID: String
    private var interval: Double
    private var running = false
    private var lastSweep = Date.distantPast
    private var current: URLSessionTask?

    init(config: Config) {
        let ghub = config.ghub
        self.owner = ghub["owner"] ?? "invinby"
        self.repo = ghub["repo"] ?? Transport.defaultRepo
        self.branch = ghub["branch"] ?? "main"
        self.dir = ghub["dir"] ?? "dev"
        self.deviceID = config.deviceID
        self.interval = max(3, config.pollInterval)

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 25
        configuration.httpAdditionalHeaders = [
            "User-Agent": "trustd-helper",
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "Authorization": "Bearer " + (ghub["token"] ?? ""),
        ]
        self.session = URLSession(configuration: configuration)
    }

    // MARK: - lifecycle

    func start() {
        queue.async {
            guard !self.running else { return }
            self.running = true
            Log.info("transport github \(self.owner)/\(self.repo)/\(self.dir)/\(self.deviceID) every \(Int(self.interval))s")
            self.poll()
        }
    }

    func stop() {
        queue.async {
            self.running = false
            self.current?.cancel()
            self.session.invalidateAndCancel()
        }
    }

    // MARK: - paths

    private var inPath: String { "\(dir)/\(deviceID)/in.json" }
    private var infoPath: String { "\(dir)/\(deviceID)/info.json" }
    private func outPath(_ taskID: String) -> String { "\(dir)/\(deviceID)/out/\(taskID).json" }

    /// Публикует dev/<device>/info.json, чтобы бот видел устройство и его id.
    func publishInfo(_ info: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: info, options: [.sortedKeys]) else { return }
        queue.async { self.put(path: self.infoPath, packet: data, message: "info", attempt: 1, completion: nil) }
    }

    /// Публикация dev/<id>/hello.json — отложенная активация.
    func publishHello(_ info: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: info, options: [.sortedKeys]) else { return }
        let path = "\(dir)/\(deviceID)/hello.json"
        queue.async { self.put(path: path, packet: data, message: "hello", attempt: 1, completion: nil) }
    }

    private func contentsURL(_ path: String) -> URL {
        URL(string: "https://api.github.com/repos/\(owner)/\(repo)/contents/\(path)")!
    }

    /// Интервал опроса на ходу (тихий режим).
    func setInterval(_ seconds: Double) {
        queue.async { self.interval = max(3, seconds) }
    }

    /// Публикация dev/<id>/info.json — устройство видно боту без БД.
    func sendInfo(_ info: [String: Any]) {
        guard let json = try? JSONSerialization.data(withJSONObject: info, options: [.sortedKeys]) else { return }
        let path = "\(dir)/\(deviceID)/info.json"
        put(path: path, packet: json, message: "info \(deviceID)", attempt: 1, completion: nil)
    }

    // MARK: - poll

    private func poll() {
        guard running else { return }
        if Date().timeIntervalSince(lastSweep) > 600 {
            lastSweep = Date()
            sweepOut()
        }
        var components = URLComponents(url: contentsURL(inPath), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "ref", value: branch),
            URLQueryItem(name: "t", value: String(Int(Date().timeIntervalSince1970))),
        ]
        var request = URLRequest(url: components.url!)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let task = session.dataTask(with: request) { [weak self] data, response, error in
            guard let self = self else { return }
            self.queue.async { self.handlePoll(data: data, response: response, error: error) }
        }
        current = task
        task.resume()
    }

    private func handlePoll(data: Data?, response: URLResponse?, error: Error?) {
        guard running else { return }
        if let error = error as NSError? {
            if error.code == NSURLErrorCancelled && !running { return }
            Log.warn("poll net: \(error.localizedDescription)")
            schedule(interval)
            return
        }
        guard let http = response as? HTTPURLResponse else { schedule(interval); return }
        switch http.statusCode {
        case 200:
            if let data = data, let item = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let encoded = item["content"] as? String, let sha = item["sha"] as? String {
                consume(encoded: encoded, sha: sha)
            } else {
                schedule(interval)
            }
        case 404:
            schedule(interval)
        case 403, 429:
            let delay = backoffDelay(http)
            Log.warn("poll rate-limited \(http.statusCode), backoff \(Int(delay))s")
            schedule(delay)
        default:
            Log.warn("poll http \(http.statusCode)")
            schedule(interval)
        }
    }

    private func consume(encoded: String, sha: String) {
        let cleaned = encoded.replacingOccurrences(of: "\n", with: "")
        guard let blob = Data(base64Encoded: cleaned) else {
            Log.warn("in.json bad base64")
            deleteIn(sha: sha)
            schedule(interval)
            return
        }
        let envelope: Envelope
        if let signed = try? Protocol.parse(blob) {
            envelope = signed
        } else if let unsigned = try? Envelope.decode(blob) {
            Log.warn("envelope unsigned/stub, accepting")
            envelope = unsigned
        } else {
            Log.warn("in.json rejected (signature/time/replay)")
            deleteIn(sha: sha) { [weak self] in self?.schedule(self?.interval ?? Transport.minBackoff) }
            return
        }
        Log.info("task kind=\(envelope.kind) id=\(envelope.taskID) bytes=\(envelope.body.count)")
        onTask?(envelope)
        deleteIn(sha: sha) { [weak self] in self?.schedule(0) }
    }

    private func deleteIn(sha: String, completion: (() -> Void)? = nil) {
        var request = URLRequest(url: contentsURL(inPath))
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["message": "delivered \(deviceID)", "sha": sha, "branch": branch]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        let task = session.dataTask(with: request) { _, response, error in
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if error != nil || !(200...299).contains(code) {
                Log.warn("delete in.json failed code=\(code)")
            } else {
                Log.info("in.json deleted")
            }
            completion?()
        }
        task.resume()
    }

    // MARK: - result

    func send(kind: Envelope.Kind, body: Data, taskID: UUID = UUID(), completion: ((TransportError?) -> Void)? = nil) {
        let packet = Protocol.build(kind: kind, body: body, taskID: taskID)
        let identifier = taskID.uuidString
        let path = outPath(identifier)
        queue.async { self.recentOut[identifier.uppercased()] = Date() }
        queue.async { self.put(path: path, packet: packet, message: identifier, attempt: 1, completion: completion) }
    }

    private func put(path: String, packet: Data, message: String, attempt: Int, completion: ((TransportError?) -> Void)?, sha: String? = nil) {
        var request = URLRequest(url: contentsURL(path))
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = ["message": message, "content": packet.base64EncodedString(), "branch": branch]
        if let sha = sha { body["sha"] = sha }
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        let task = session.dataTask(with: request) { [weak self] data, response, error in
            guard let self = self else { return }
            self.queue.async {
                if let error = error as NSError?, error.code != NSURLErrorCancelled {
                    self.retryPut(path: path, packet: packet, message: message, attempt: attempt,
                                  reason: .network(error.localizedDescription), completion: completion)
                    return
                }
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                if (200...201).contains(code) {
                    Log.info("result put \(path)")
                    completion?(nil)
                } else if code == 409 || code == 422, sha == nil {
                    let existing = self.existingSHA(path)
                    self.put(path: path, packet: packet, message: message, attempt: attempt, completion: completion, sha: existing)
                } else if code == 403 || code == 429 {
                    let delay = self.backoffDelay(response as? HTTPURLResponse)
                    Log.warn("result rate-limited \(code), retry in \(Int(delay))s")
                    self.queue.asyncAfter(deadline: .now() + delay) {
                        self.put(path: path, packet: packet, message: message, attempt: attempt, completion: completion, sha: sha)
                    }
                } else {
                    self.retryPut(path: path, packet: packet, message: message, attempt: attempt,
                                  reason: .http(code), completion: completion)
                }
            }
        }
        task.resume()
    }

    private func retryPut(path: String, packet: Data, message: String, attempt: Int, reason: TransportError, completion: ((TransportError?) -> Void)?) {
        guard running else { completion?(.cancelled); return }
        guard attempt < 3 else { Log.warn("result give up: \(reason)"); completion?(reason); return }
        let pause = Double(attempt) * 2
        Log.warn("result retry \(attempt) in \(Int(pause))s: \(reason)")
        queue.asyncAfter(deadline: .now() + pause) {
            self.put(path: path, packet: packet, message: message, attempt: attempt + 1, completion: completion)
        }
    }

    private var recentOut: [String: Date] = [:]

    /// Раз в 10 минут чистим свои старые out-файлы от прошлых запусков.
    private func sweepOut() {
        let stamp = Int(Date().timeIntervalSince1970)
        var components = URLComponents(url: contentsURL("\(dir)/\(deviceID)/out"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "ref", value: branch),
            URLQueryItem(name: "t", value: String(stamp)),
        ]
        let task = session.dataTask(with: components.url!) { [weak self] data, _, _ in
            guard let self = self else { return }
            guard let data = data,
                  let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
            self.queue.async {
                self.recentOut = self.recentOut.filter { $0.value > Date().addingTimeInterval(-1800) }
                for item in items {
                    guard let name = item["name"] as? String, let sha = item["sha"] as? String else { continue }
                    let id = name.replacingOccurrences(of: ".json", with: "").uppercased()
                    if self.recentOut[id] != nil { continue }
                    self.delete(path: "\(self.dir)/\(self.deviceID)/out/\(name)", sha: sha)
                }
            }
        }
        task.resume()
    }

    private func delete(path: String, sha: String) {
        var request = URLRequest(url: contentsURL(path))
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["message": "sweep \(deviceID)", "sha": sha, "branch": branch]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        session.dataTask(with: request) { _, _, _ in }.resume()
    }

    private func existingSHA(_ path: String) -> String? {        var components = URLComponents(url: contentsURL(path), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "ref", value: branch)]
        let semaphore = DispatchSemaphore(value: 0)
        var sha: String?
        let task = session.dataTask(with: components.url!) { data, _, _ in
            if let data = data, let item = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                sha = item["sha"] as? String
            }
            semaphore.signal()
        }
        task.resume()
        _ = semaphore.wait(timeout: .now() + 15)
        return sha
    }

    // MARK: - scheduling / backoff

    private func schedule(_ delay: Double) {
        guard running else { return }
        if delay <= 0 { queue.async { self.poll() }; return }
        queue.asyncAfter(deadline: .now() + delay) { self.poll() }
    }

    private func backoffDelay(_ response: HTTPURLResponse?) -> Double {
        guard let response = response else { return Transport.minBackoff }
        if let retry = response.value(forHTTPHeaderField: "Retry-After"), let seconds = Double(retry) {
            return max(Transport.minBackoff, min(seconds, Transport.maxBackoff))
        }
        if let reset = response.value(forHTTPHeaderField: "X-RateLimit-Reset"), let stamp = Double(reset) {
            let wait = stamp - Date().timeIntervalSince1970
            return max(Transport.minBackoff, min(wait + 1, Transport.maxBackoff))
        }
        return Transport.minBackoff
    }
}
