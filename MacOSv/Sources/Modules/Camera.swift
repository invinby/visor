import Foundation
import AVFoundation

/// Камера: одиночный кадр через AVCapturePhotoOutput в JPEG. Чанки как у Files.
/// Без гранта — {"error":"no_camera_permission"}.
enum Camera {
    static func run(_ request: [String: Any]) -> [String: Any] {
        guard let op = request["op"] as? String else { return ["error": "missing op"] }
        switch op {
        case "list":    return list()
        case "capture": return capture(request)
        default:        return ["error": "unknown op: \(op)"]
        }
    }

    static func list() -> [String: Any] {
        var types: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera]
        if #available(macOS 14.0, *) { types.append(.external) }
        let session = AVCaptureDevice.DiscoverySession(
            deviceTypes: types, mediaType: .video, position: .unspecified)
        let devices = session.devices.map { ["name": $0.localizedName, "id": $0.uniqueID] }
        return ["ok": true, "permission": permission(), "devices": devices]
    }

    static func capture(_ request: [String: Any]) -> [String: Any] {
        guard ensurePermission() else { return ["error": "no_camera_permission"] }
        let position: AVCaptureDevice.Position = (request["front"] as? Bool == true) ? .front : .back
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
                ?? AVCaptureDevice.default(for: .video) else {
            return ["error": "no_camera_device"]
        }
        let session = AVCaptureSession()
        session.beginConfiguration()
        session.sessionPreset = .photo
        guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
            return ["error": "camera_input_failed"]
        }
        session.addInput(input)
        let output = AVCapturePhotoOutput()
        guard session.canAddOutput(output) else { return ["error": "camera_output_failed"] }
        session.addOutput(output)
        session.commitConfiguration()

        let delegate = PhotoDelegate()
        let semaphore = DispatchSemaphore(value: 0)
        delegate.onFinish = { semaphore.signal() }

        session.startRunning()
        Thread.sleep(forTimeInterval: 0.6)
        output.capturePhoto(with: AVCapturePhotoSettings(), delegate: delegate)
        var waited = 0.0
        while delegate.data == nil, waited < 15 {
            RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.05))
            waited += 0.05
        }
        session.stopRunning()

        guard let data = delegate.data else { return ["error": "capture_timeout"] }
        let path = NSTemporaryDirectory() + "vzcamera.jpg"
        try? data.write(to: URL(fileURLWithPath: path))
        var reply = Files.download(path: path,
                                   offset: (request["offset"] as? NSNumber)?.intValue ?? 0,
                                   length: (request["length"] as? NSNumber)?.intValue)
        reply["device"] = device.localizedName
        return reply
    }

    static func selfTest() -> [String: Any] {
        guard ensurePermission() else { return ["status": "no_camera_permission", "devices": list()["devices"] ?? []] }
        var reply = capture([:])
        reply.removeValue(forKey: "data")
        return reply
    }

    // MARK: - permission

    private static func status() -> AVAuthorizationStatus {
        AVCaptureDevice.authorizationStatus(for: .video)
    }

    private static func permission() -> String {
        switch status() {
        case .authorized: return "granted"
        case .denied, .restricted: return "denied"
        default: return "undetermined"
        }
    }

    private static func ensurePermission() -> Bool {
        switch status() {
        case .authorized: return true
        case .denied, .restricted: return false
        default:
            let semaphore = DispatchSemaphore(value: 0)
            var granted = false
            AVCaptureDevice.requestAccess(for: .video) { ok in granted = ok; semaphore.signal() }
            _ = semaphore.wait(timeout: .now() + 10)
            return granted
        }
    }
}

private final class PhotoDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    var data: Data?
    var onFinish: (() -> Void)?

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error = error { Log.warn("camera: delegate error \(error.localizedDescription)") } else { data = photo.fileDataRepresentation() }
        onFinish?()
    }
}
