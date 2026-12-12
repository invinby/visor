import Foundation
import AppKit
import QuartzCore
import CoreGraphics
import ApplicationServices
import AudioToolbox

/// Все приколы: реестр с отменой, окна поверх всего, восстановление состояния.
/// Никаких osascript — только AppKit/CoreGraphics/Accessibility API.

// MARK: - UI-поток AppKit

enum EffectUI {
    private static var started = false

    /// Главный поток становится потоком AppKit: agent.run() заканчивается
    /// этим вызовом, поэтому NSUpdateCycle живёт там, где требует AppKit.
    static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.run()
    }

    static func start() {
        guard !started else { return }
        started = true
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    static func sync(_ block: @escaping () -> Void) {
        start()
        if Thread.isMainThread { block() } else { DispatchQueue.main.async(execute: block) }
    }
}

// MARK: - реестр

final class EffectRegistry {
    static let shared = EffectRegistry()

    private var windows: [String: [NSWindow]] = [:]
    private var timers: [String: [Timer]] = [:]
    private var processes: [String: [Process]] = [:]
    private var cleanups: [String: [() -> Void]] = [:]
    private var active = Set<String>()

    func track(_ window: NSWindow, _ category: String) {
        windows[category, default: []].append(window)
        active.insert(category)
        window.orderFrontRegardless()
    }

    func timer(_ timer: Timer, _ category: String) {
        timers[category, default: []].append(timer)
        active.insert(category)
    }

    func process(_ process: Process, _ category: String) {
        processes[category, default: []].append(process)
        active.insert(category)
    }

    func cleanup(_ category: String, _ block: @escaping () -> Void) {
        cleanups[category, default: []].append(block)
    }

    func isActive(_ category: String) -> Bool { active.contains(category) }

    func stop(_ category: String) {
        EffectUI.sync { [weak self] in
            guard let self = self else { return }
            self.timers[category]?.forEach { $0.invalidate() }
            self.timers[category] = nil
            self.processes[category]?.forEach { if $0.isRunning { $0.terminate() } }
            self.processes[category] = nil
            self.windows[category]?.forEach { window in
                window.ignoresMouseEvents = true
                window.orderOut(nil)
                window.close()
            }
            self.windows[category] = nil
            self.cleanups[category]?.forEach { $0() }
            self.cleanups[category] = nil
            self.active.remove(category)
        }
    }

    func stopAll() {
        let categories = Array(active)
        for category in categories { stop(category) }
    }
}

// MARK: - окна

enum EffectWindow {
    static func screen() -> NSRect {
        (NSScreen.main ?? NSScreen.screens.first)?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    static func make(rect: NSRect? = nil, background: NSColor, level: NSWindow.Level = .screenSaver) -> NSWindow {
        let window = NSWindow(
            contentRect: rect ?? screen(),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.level = level
        window.backgroundColor = background
        window.isOpaque = true
        window.hasShadow = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        return window
    }

    static func label(_ text: String, size: CGFloat, color: NSColor, align: NSTextAlignment = .center) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = .monospacedSystemFont(ofSize: size, weight: .regular)
        field.textColor = color
        field.alignment = align
        field.maximumNumberOfLines = 0
        field.lineBreakMode = .byWordWrapping
        return field
    }
}

// MARK: - звук

enum EffectSound {
    private static let rate = 22050

    static func wav(_ samples: [Int16]) -> Data {
        var data = Data()
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); u32(UInt32(36 + samples.count * 2))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); u32(16); u16(1); u16(1)
        u32(UInt32(rate)); u32(UInt32(rate * 2)); u16(2); u16(16)
        data.append(contentsOf: Array("data".utf8)); u32(UInt32(samples.count * 2))
        for sample in samples { u16(UInt16(bitPattern: sample)) }
        return data
    }

    static func synth(duration: Double, _ body: (Double) -> Double) -> [Int16] {
        let count = Int(duration * Double(rate))
        return (0..<count).map { index in
            let t = Double(index) / Double(rate)
            return Int16(max(-1, min(1, body(t))) * 0.7 * 32767)
        }
    }

    static func sweep(_ from: Double, _ to: Double, _ duration: Double) -> [Int16] {
        synth(duration: duration) { t in
            let f = from + (to - from) * (t / duration)
            return sin(2 * .pi * f * t)
        }
    }

    static func noise(_ duration: Double, amp: Double = 0.8) -> [Int16] {
        synth(duration: duration) { _ in Double.random(in: -amp...amp) }
    }

    @discardableResult
    static func play(_ samples: [Int16], _ category: String) -> Process? {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("effect-\(UUID().uuidString).wav")
        do { try wav(samples).write(to: url) } catch { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/afplay")
        process.arguments = [url.path]
        process.terminationHandler = { _ in try? FileManager.default.removeItem(at: url) }
        try? process.run()
        EffectRegistry.shared.process(process, category)
        return process
    }

    static func say(_ text: String, voice: String = "Samantha", rate: Int = 180) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        process.arguments = ["-v", voice, "-r", String(rate), text]
        try? process.run()
        EffectRegistry.shared.process(process, "sound")
    }
}

// MARK: - публичный вход

enum Effect {
    static func run(_ id: String, category: String, args: [String: Any]) -> [String: Any] {
        EffectUI.start()
        var handled = true
        EffectUI.sync {
            switch id {
            case "screamer": screamer()
            case "roll": roll(Int(args["n"] as? Int ?? 2))
            case "matrix": matrix()
            case "panic": kernelPanic()
            case "update": fakeUpdate()
            case "invert": invert()
            case "hideicons": hideIcons()
            case "black": black()
            case "shake": shake(times: 4)
            case "flashlight": _ = flashlight(args)
            case "banner": _ = banner(args)
            case "siren": siren()
            case "scream": scream()
            case "morse": morse()
            case "fart": fart()
            case "volume": volumeJump()
            case "clock": EffectSound.say("Сейчас \(clock())")
            case "whisper": EffectSound.say("тихо-тихо, я всё вижу", voice: "Whisper", rate: 120)
            case "laugh": EffectSound.say("ха-ха-ха-ха", voice: "Zarvox")
            case "pisk": pisk()
            case "clicker": clicker(Int(args["n"] as? Int ?? 60))
            case "capsdisco": capsdisco()
            case "cursorcircle": cursorcircle()
            case "glitchcursor": glitchcursor()
            case "typeactive": typeactive(args["text"] as? String ?? "Это не я. Это syspolicyd.")
            case "windowspam": windowspam(Int(args["n"] as? Int ?? 25))
            case "fakevirus": fakevirus()
            case "alertloop": alertloop()
            case "clipspam": clipspam()
            case "reversetype": reversetype()
            case "ghosttyper": ghosttyper()
            case "earthquake": earthquake()
            case "fakedelsystem": fakedelsystem()
            case "wallpaper": wallpaper(args["url"] as? String)
            case "restorewallpaper": restorewallpaper()
            case "catransom": catransom()
            case "nyan": nyan()
            case "confetti": confetti()
            case "fakebattery": fakebattery()
            case "fbilock": fbilock()
            case "asciirickroll": asciirickroll()
            case "randsite": randsite()
            default: handled = false
            }
        }
        return handled ? ["ok": true, "effect": id] : ["error": "unknown effect: \(id)"]
    }

    static func stop(_ category: String?) {
        EffectUI.start()
        if let category = category, category != "all" {
            EffectRegistry.shared.stop(category)
        } else {
            EffectRegistry.shared.stopAll()
        }
    }

    // MARK: helpers

    static func clock() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: Date())
    }

    static func run(_ path: String, _ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        try? process.run()
    }
}

// MARK: - анимационные вьюхи

