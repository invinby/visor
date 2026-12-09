import Foundation
import CoreGraphics
import ImageIO

/// Экранный модуль: список дисплеев и снимок через CGDisplayCreateImage
/// в JPEG q0.7. Отдача чанками offset/length/eof. Без гранта — код ошибки.
enum Screen {
    static func run(_ request: [String: Any]) -> [String: Any] {
        guard let op = request["op"] as? String else { return ["error": "missing op"] }
        switch op {
        case "list":    return list()
        case "capture": return capture(request)
        default:        return ["error": "unknown op: \(op)"]
        }
    }

    // MARK: - list

    static func list() -> [String: Any] {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(max(count, 1)))
        CGGetOnlineDisplayList(count, &ids, &count)
        let main = CGMainDisplayID()
        var displays: [[String: Any]] = []
        for id in ids.prefix(Int(count)) {
            displays.append([
                "id": Int(id),
                "width": CGDisplayPixelsWide(id),
                "height": CGDisplayPixelsHigh(id),
                "main": id == main,
            ])
        }
        return ["ok": true, "permission": permission(), "displays": displays]
    }

    // MARK: - capture

    static func capture(_ request: [String: Any]) -> [String: Any] {
        if !CGPreflightScreenCaptureAccess() {
            _ = CGRequestScreenCaptureAccess()
            return ["error": "no_screen_permission"]
        }
        let id = CGDirectDisplayID((request["display"] as? NSNumber)?.uint32Value ?? CGMainDisplayID())
        let offset = (request["offset"] as? NSNumber)?.intValue ?? 0
        let length = (request["length"] as? NSNumber)?.intValue
        let path = tempPath(id)

        if offset == 0 {
            guard let image = CGDisplayCreateImage(id) else { return ["error": "capture failed"] }
            guard encode(image, quality: 0.7, to: path) else { return ["error": "encode failed"] }
        }
        var reply = Files.download(path: path, offset: offset, length: length)
        reply["display"] = Int(id)
        return reply
    }

    private static func encode(_ image: CGImage, quality: Double, to path: String) -> Bool {
        let url = URL(fileURLWithPath: path)
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL, "public.jpeg" as CFString, 1, nil) else { return false }
        let options = [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        CGImageDestinationAddImage(destination, image, options)
        return CGImageDestinationFinalize(destination)
    }

    private static func tempPath(_ id: CGDirectDisplayID) -> String {
        NSTemporaryDirectory() + "vzscreen-\(id).jpg"
    }

    private static func permission() -> String {
        CGPreflightScreenCaptureAccess() ? "granted" : "denied"
    }

    // MARK: - selftest

    static func selfTest() -> [String: Any] {
        if !CGPreflightScreenCaptureAccess() {
            _ = CGRequestScreenCaptureAccess()
            return ["status": "no_screen_permission", "displays": list()["displays"] ?? []]
        }
        var reply = capture(["display": NSNumber(value: CGMainDisplayID())])
        reply.removeValue(forKey: "data")
        return reply
    }
}
