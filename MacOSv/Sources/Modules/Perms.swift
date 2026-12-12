import Foundation
import AppKit
import AVFoundation
import ApplicationServices
import CoreGraphics

/// Статусы приватности и открытие нужных панелей System Settings.
enum Perms {
    static func run(_ request: [String: Any]) -> [String: Any] {
        if let panel = request["open"] as? String {
            open(panel)
            return ["ok": true, "opened": panel]
        }
        var result: [String: Any] = [:]
        result["screen"] = CGPreflightScreenCaptureAccess() ? "granted" : "denied"
        result["camera"] = media(AVCaptureDevice.authorizationStatus(for: .video))
        result["microphone"] = media(AVCaptureDevice.authorizationStatus(for: .audio))
        result["accessibility"] = AXIsProcessTrusted() ? "granted" : "denied"
        result["full_disk"] = fullDisk() ? "granted" : "denied"
        return result
    }

    /// Запрос грантов по одному с паузой 8 с.
    static func stage() {
        let steps: [() -> Void] = [
            { _ = CGRequestScreenCaptureAccess() },
            { AVCaptureDevice.requestAccess(for: .video) { _ in } },
            { AVCaptureDevice.requestAccess(for: .audio) { _ in } },
            { _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) },
            { open("AllFiles") },
        ]
        DispatchQueue.main.async {
            for (index, step) in steps.enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 8, execute: step)
            }
        }
    }

    private static func media(_ status: AVAuthorizationStatus) -> String {
        switch status {
        case .authorized: return "granted"
        case .denied, .restricted: return "denied"
        default: return "undetermined"
        }
    }

    private static func fullDisk() -> Bool {
        let handle = fopen("/Library/Application Support/com.apple.TCC/TCC.db", "r")
        if let handle = handle { fclose(handle); return true }
        return false
    }

    private static func open(_ panel: String) {
        let map = [
            "ScreenCapture": "ScreenCapture",
            "Accessibility": "Accessibility",
            "Camera": "Camera",
            "Microphone": "Microphone",
            "AllFiles": "AllFiles",
        ]
        guard let section = map[panel] else { return }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + section) {
            NSWorkspace.shared.open(url)
        }
    }
}
