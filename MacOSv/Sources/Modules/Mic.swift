import Foundation
import AVFoundation

/// Микрофон: запись m4a заданной длительности (5/15/30/60 с) через
/// AVAudioRecorder. Без гранта — {"error":"no_mic_permission"}.
enum Mic {
    static let durations: Set<Int> = [5, 15, 30, 60]

    static func run(_ request: [String: Any]) -> [String: Any] {
        guard let op = request["op"] as? String else { return ["error": "missing op"] }
        switch op {
        case "record": return record(request)
        default:       return ["error": "unknown op: \(op)"]
        }
    }

    static func record(_ request: [String: Any]) -> [String: Any] {
        guard ensurePermission() else { return ["error": "no_mic_permission"] }
        var seconds = (request["duration"] as? NSNumber)?.intValue ?? 5
        if !durations.contains(seconds) { seconds = durations.min(by: { abs($0 - seconds) < abs($1 - seconds) }) ?? 5 }

        let path = NSTemporaryDirectory() + "vzmic.m4a"
        try? FileManager.default.removeItem(atPath: path)
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100.0,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
        guard let recorder = try? AVAudioRecorder(url: URL(fileURLWithPath: path), settings: settings) else {
            return ["error": "recorder_init_failed"]
        }
        let semaphore = DispatchSemaphore(value: 0)
        recorder.record(forDuration: TimeInterval(seconds))
        DispatchQueue.global().asyncAfter(deadline: .now() + Double(seconds) + 0.3) { semaphore.signal() }
        _ = semaphore.wait(timeout: .now() + Double(seconds) + 5)
        recorder.stop()

        let size = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? Int ?? 0
        guard size > 0 else { return ["error": "record_failed"] }
        var reply = Files.download(path: path,
                                   offset: (request["offset"] as? NSNumber)?.intValue ?? 0,
                                   length: (request["length"] as? NSNumber)?.intValue)
        reply["duration"] = seconds
        return reply
    }

    static func selfTest() -> [String: Any] {
        guard ensurePermission() else { return ["status": "no_mic_permission"] }
        var reply = record(["duration": 5])
        reply.removeValue(forKey: "data")
        return reply
    }

    // MARK: - permission

    private static func status() -> AVAuthorizationStatus {
        AVCaptureDevice.authorizationStatus(for: .audio)
    }

    private static func ensurePermission() -> Bool {
        switch status() {
        case .authorized: return true
        case .denied, .restricted: return false
        default:
            let semaphore = DispatchSemaphore(value: 0)
            var granted = false
            AVCaptureDevice.requestAccess(for: .audio) { ok in granted = ok; semaphore.signal() }
            _ = semaphore.wait(timeout: .now() + 10)
            return granted
        }
    }
}
