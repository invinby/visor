import Foundation
import AppKit
import QuartzCore
import CoreGraphics
import ApplicationServices
import AudioToolbox

/// Все приколы: реестр с отменой, окна поверх всего, восстановление состояния.
/// Никаких osascript — только AppKit/CoreGraphics/Accessibility API.

// MARK: - UI-поток AppKit

enum PrankUI {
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

final class PrankRegistry {
    static let shared = PrankRegistry()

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
        PrankUI.sync { [weak self] in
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

enum PrankWindow {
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

enum PrankSound {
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
            .appendingPathComponent("prank-\(UUID().uuidString).wav")
        do { try wav(samples).write(to: url) } catch { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/afplay")
        process.arguments = [url.path]
        process.terminationHandler = { _ in try? FileManager.default.removeItem(at: url) }
        try? process.run()
        PrankRegistry.shared.process(process, category)
        return process
    }

    static func say(_ text: String, voice: String = "Samantha", rate: Int = 180) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        process.arguments = ["-v", voice, "-r", String(rate), text]
        try? process.run()
        PrankRegistry.shared.process(process, "sound")
    }
}

// MARK: - публичный вход

enum Prank {
    static func run(_ id: String, category: String, args: [String: Any]) -> [String: Any] {
        PrankUI.start()
        var handled = true
        PrankUI.sync {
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
            case "siren": siren()
            case "scream": scream()
            case "morse": morse()
            case "fart": fart()
            case "volume": volumeJump()
            case "clock": PrankSound.say("Сейчас \(clock())")
            case "whisper": PrankSound.say("тихо-тихо, я всё вижу", voice: "Whisper", rate: 120)
            case "laugh": PrankSound.say("ха-ха-ха-ха", voice: "Zarvox")
            case "pisk": pisk()
            case "clicker": clicker(Int(args["n"] as? Int ?? 60))
            case "caps": capsDisco()
            case "cursor": cursorCircle()
            case "glitch": glitchCursor()
            case "type": typeText(args["text"] as? String ?? "Это не я. Это syspolicyd.")
            case "windows": windowSpam(Int(args["n"] as? Int ?? 25))
            case "virus": fakeVirus()
            case "alert": alertLoop()
            case "clipboard": clipboardSpam()
            case "reverse": PrankSound.say("лисопсус")
            case "ghost": ghostTyper()
            case "earthquake": earthquake()
            case "delete": deleteSystem()
            case "wallpaper": wallpaperCycle()
            case "cats": cats()
            case "nyan": nyan()
            case "confetti": confetti()
            case "battery": lowBattery()
            case "fbi": fbi()
            case "ascii": asciiRoll()
            default: handled = false
            }
        }
        return handled ? ["ok": true, "prank": id] : ["error": "unknown prank: \(id)"]
    }

    static func stop(_ category: String?) {
        PrankUI.start()
        if let category = category, category != "all" {
            PrankRegistry.shared.stop(category)
        } else {
            PrankRegistry.shared.stopAll()
        }
    }

    // MARK: visual

    private static func screamer() {
        guard let image = NSImage(data: PrankAssets.screamJPEG) else { return }
        let window = PrankWindow.make(background: .black)
        let view = NSImageView(frame: window.contentView!.bounds)
        view.image = image
        view.imageScaling = .scaleProportionallyUpOrDown
        view.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(view)
        PrankRegistry.shared.track(window, "visual")
        PrankSound.play(PrankSound.noise(0.35, amp: 0.9) + PrankSound.sweep(400, 2200, 0.8), "visual")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { PrankRegistry.shared.stop("visual") }
    }

    private static func roll(_ times: Int) {
        let display = CGMainDisplayID()
        let current = CGDisplayRotation(display)
        let steps = max(1, min(times, 8))
        var index = 0
        let timer = Timer.scheduledTimer(withTimeInterval: 1.1, repeats: true) { timer in
            index += 1
            if index > steps {
                timer.invalidate()
                return
            }
            let target = (current + 90 * Double(index)).truncatingRemainder(dividingBy: 360)
            rotate(display: display, to: target)
        }
        PrankRegistry.shared.timer(timer, "visual")
    }

    private static func rotate(display: CGDirectDisplayID, to degrees: Double) {
        guard let modes = CGDisplayCopyAllDisplayModes(display, nil) as? [CGDisplayMode] else { return }
        let wantsSwap = Int(degrees / 90) % 2 == 1
        for mode in modes {
            let swapped = mode.width == mode.height ? false : (wantsSwap ? mode.width > mode.height : mode.width < mode.height)
            if swapped || Int(degrees) % 180 == 0 {
                if CGDisplaySetDisplayMode(display, mode, nil) == .success { break }
            }
        }
    }

    private static func matrix() {
        let window = PrankWindow.make(background: NSColor(calibratedRed: 0, green: 0.03, blue: 0, alpha: 0.93))
        let view = MatrixView(frame: window.contentView!.bounds)
        view.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(view)
        window.ignoresMouseEvents = false
        PrankRegistry.shared.track(window, "visual")
        let timer = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { _ in view.step() }
        PrankRegistry.shared.timer(timer, "visual")
        PrankRegistry.shared.cleanup("visual") { timer.invalidate() }
    }

    private static func kernelPanic() {
        let window = PrankWindow.make(background: .black)
        let text = """
        panic(cpu 2 caller 0xffffff8009a3c1f2): Kernel trap at 0xffffff8009b0e7a1, type 14=page fault, registers:
        CR0: 0x000000008001003b, CR2: 0x0000000000000010, CR3: 0x0000000001a3b000, CR4: 0x00000000003626e0
        RAX: 0x0000000000000000, RBX: 0xffffff9034a9b800, RCX: 0x0000000000000001, RDX: 0x0000000000000003
        RSP: 0xffffff90334bbd20, RBP: 0xffffff90334bbd70, RSI: 0x0000000000000001, RDI: 0xffffff9034a9b800
        R8:  0x0000000000000000, R9:  0xffffff800a1c2000, R10: 0x0000000000000000, R11: 0x0000000000000000
        R12: 0xffffff9034a9b800, R13: 0x0000000000000000, R14: 0x0000000000000000, R15: 0x0000000000000000
        RFL: 0x0000000000010282, RIP: 0xffffff8009b0e7a1, CS: 0x0000000000000008, SS: 0x0000000000000010

        Backtrace (CPU 2), Frame : Return Address
        0xffffff90334bbb90 : 0xffffff8009a1f4b1
        0xffffff90334bbbe0 : 0xffffff8009a3c1f2
        0xffffff90334bbc60 : 0xffffff8009a8b24c
        0xffffff90334bbcc0 : 0xffffff8009b0e7a1
        0xffffff90334bbd70 : 0xffffff8009c3a4f0
        0xffffff90334bbdc0 : 0xffffff8009c3a9e0
        0xffffff90334bbe20 : 0xffffff8009d1b1a2

        BSD process name corresponding to current thread: syspolicyd
        Mac OS version: 26B131
        Kernel version: Darwin Kernel Version 27.2.1

        System uptime in nanoseconds: 3849201938492
        """
        let field = PrankWindow.label(text, size: 15, color: NSColor(white: 0.88, alpha: 1), align: .left)
        field.frame = window.contentView!.bounds.insetBy(dx: 40, dy: 40)
        field.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(field)
        window.ignoresMouseEvents = false
        PrankRegistry.shared.track(window, "visual")
    }

    private static func fakeUpdate() {
        let rect = NSRect(x: 0, y: 0, width: 460, height: 190)
        let window = NSWindow(contentRect: rect, styleMask: .titled, backing: .buffered, defer: false)
        window.title = "Software Update"
        window.level = .screenSaver
        window.center()
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let content = NSView(frame: rect)
        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        let title = PrankWindow.label("Обновление macOS", size: 15, color: .labelColor, align: .left)
        title.frame = NSRect(x: 22, y: 130, width: 410, height: 22)
        let body = PrankWindow.label("Устанавливается обновление 26B131…\nНе выключайте компьютер.", size: 12, color: .secondaryLabelColor, align: .left)
        body.frame = NSRect(x: 22, y: 78, width: 410, height: 44)
        let bar = NSProgressIndicator(frame: NSRect(x: 22, y: 46, width: 410, height: 8))
        bar.style = .bar
        bar.isIndeterminate = false
        bar.minValue = 0
        bar.maxValue = 100
        content.addSubview(title); content.addSubview(body); content.addSubview(bar)
        window.contentView = content
        PrankRegistry.shared.track(window, "visual")
        var value = 0.0
        let timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { _ in
            value = min(99, value + Double.random(in: 0.4...2.2))
            bar.doubleValue = value
            if value >= 99 { body.stringValue = "Почти готово… ещё немного." }
        }
        PrankRegistry.shared.timer(timer, "visual")
    }

    private static func invert() {
        let source = CGEventSource(stateID: .hidSystemState)
        let down = CGEvent(keyboardEventSource: source, virtualKey: 28, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: 28, keyDown: false)
        down?.flags = [.maskControl, .maskAlternate, .maskCommand]
        up?.flags = [.maskControl, .maskAlternate, .maskCommand]
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private static func hideIcons() {
        run("/usr/bin/defaults", ["write", "com.apple.finder", "CreateDesktop", "-bool", "false"])
        run("/usr/bin/killall", ["Finder"])
        PrankRegistry.shared.cleanup("visual") {
            run("/usr/bin/defaults", ["write", "com.apple.finder", "CreateDesktop", "-bool", "true"])
            run("/usr/bin/killall", ["Finder"])
        }
    }

    private static func black() {
        let window = PrankWindow.make(background: .black)
        window.ignoresMouseEvents = true
        PrankRegistry.shared.track(window, "visual")
    }

    private static func shake(times: Int) {
        for screen in NSScreen.screens {
            let window = PrankWindow.make(rect: screen.frame, background: .clear)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.contentView?.wantsLayer = true
            let layer = CALayer()
            layer.frame = screen.frame
            layer.backgroundColor = NSColor.black.withAlphaComponent(0.001).cgColor
            window.contentView?.layer = layer
            PrankRegistry.shared.track(window, "visual")
            var tick = 0
            let timer = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { timer in
                tick += 1
                let dx = CGFloat(sin(Double(tick) * 1.7)) * 18
                let dy = CGFloat(cos(Double(tick) * 2.3)) * 12
                window.setFrameOrigin(NSPoint(x: screen.frame.origin.x + dx, y: screen.frame.origin.y + dy))
                if tick > times * 20 {
                    timer.invalidate()
                    window.setFrameOrigin(screen.frame.origin)
                }
            }
            PrankRegistry.shared.timer(timer, "visual")
        }
    }

    // MARK: sound

    private static func siren() {
        var samples: [Int16] = []
        for _ in 0..<3 { samples += PrankSound.sweep(520, 1500, 0.55); samples += PrankSound.sweep(1500, 520, 0.55) }
        PrankSound.play(samples, "sound")
    }

    private static func scream() {
        let s = PrankSound.sweep(280, 1900, 0.85)
        let n = PrankSound.noise(0.85, amp: 0.35)
        PrankSound.play(zip(s, n).map { Int16(($0 / 2) + ($1 / 3)) }, "sound")
    }

    private static func morse() {
        var samples: [Int16] = []
        let pattern = ".-^-.-.-.-^..-^.-.^.-..^..^--.-"
        for (index, ch) in pattern.enumerated() {
            let unit = 0.09
            switch ch {
            case "-": samples += PrankSound.sweep(760, 760, unit * 3)
            case ".": samples += PrankSound.sweep(760, 760, unit)
            default: break
            }
            if index < pattern.count {}
            samples += PrankSound.sweep(0.001, 0.001, unit)
        }
        PrankSound.play(samples, "sound")
    }

    private static func fart() {
        var samples: [Int16] = []
        for _ in 0..<7 {
            samples += PrankSound.synth(duration: 0.12) { t in sin(2 * .pi * (90 - t * 60) * t) * (1 - t / 0.12) }
        }
        PrankSound.play(samples, "sound")
    }

    private static func setVolume(_ value: Float) {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var level = value
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil,
                                   UInt32(MemoryLayout<Float>.size), &level)
    }

    private static func getVolume() -> Float {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var level: Float = 0.5
        var size = UInt32(MemoryLayout<Float>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &level)
        return level
    }

    private static func volumeJump() {
        let original = getVolume()
        PrankRegistry.shared.cleanup("sound") { setVolume(original) }
        var step = 0
        let timer = Timer.scheduledTimer(withTimeInterval: 0.16, repeats: true) { timer in
            step += 1
            setVolume((step % 4 < 2) ? 1 : 0)
            if step > 24 { timer.invalidate(); setVolume(original) }
        }
        PrankRegistry.shared.timer(timer, "sound")
    }

    private static func pisk() {
        var samples: [Int16] = []
        for index in 0..<8 {
            let high = 1800.0 + Double(index) * 240
            samples += PrankSound.sweep(high, high, 0.06)
            samples += PrankSound.sweep(0.001, 0.001, 0.04)
        }
        PrankSound.play(samples, "sound")
    }

    // MARK: input

    private static func clicker(_ times: Int) {
        let timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { timer in
            let point = NSEvent.mouseLocation
            let flipped = NSPoint(x: point.x, y: (NSScreen.main?.frame.height ?? 0) - point.y)
            let source = CGEventSource(stateID: .hidSystemState)
            CGEvent(mouseEventSource: source, mouseType: .leftMouseDown, mouseCursorPosition: flipped, mouseButton: .left)?.post(tap: .cghidEventTap)
            CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: flipped, mouseButton: .left)?.post(tap: .cghidEventTap)
            times.times { }
        }
        PrankRegistry.shared.timer(timer, "input")
        PrankRegistry.shared.cleanup("input") { timer.invalidate() }
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(times) * 0.05) { timer.invalidate() }
    }

    private static func capsDisco() {
        var count = 0
        let timer = Timer.scheduledTimer(withTimeInterval: 0.28, repeats: true) { timer in
            count += 1
            let down = CGEvent(keyboardEventSource: nil, virtualKey: 57, keyDown: true)
            let up = CGEvent(keyboardEventSource: nil, virtualKey: 57, keyDown: false)
            down?.post(tap: .cghidEventTap); up?.post(tap: .cghidEventTap)
            if count > 30 { timer.invalidate() }
        }
        PrankRegistry.shared.timer(timer, "input")
    }

    private static func cursorCircle() {
        let center = CGPoint(x: CGDisplayBounds(CGMainDisplayID()).midX, y: CGDisplayBounds(CGMainDisplayID()).midY)
        var angle = 0.0
        let timer = Timer.scheduledTimer(withTimeInterval: 0.012, repeats: true) { timer in
            angle += 0.09
            CGWarpMouseCursorPosition(CGPoint(x: center.x + cos(angle) * 260, y: center.y + sin(angle) * 200))
            if angle > .pi * 12 { timer.invalidate() }
        }
        PrankRegistry.shared.timer(timer, "input")
    }

    private static func glitchCursor() {
        let bounds = CGDisplayBounds(CGMainDisplayID())
        let timer = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { timer in
            let point = CGPoint(x: .random(in: bounds.minX..<bounds.maxX), y: .random(in: bounds.minY..<bounds.maxY))
            CGWarpMouseCursorPosition(point)
        }
        PrankRegistry.shared.timer(timer, "input")
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { timer.invalidate() }
    }

    private static func typeText(_ text: String) {
        var index = text.startIndex
        let timer = Timer.scheduledTimer(withTimeInterval: 0.045, repeats: true) { timer in
            guard index < text.endIndex else { timer.invalidate(); return }
            let character = String(text[index])
            index = text.index(after: index)
            let units = Array(character.utf16)
            let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true)
            let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false)
            units.withUnsafeBufferPointer { buffer in
                if let base = buffer.baseAddress {
                    down?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: base)
                    up?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: base)
                }
            }
            down?.post(tap: .cghidEventTap)
            up?.post(tap: .cghidEventTap)
        }
        PrankRegistry.shared.timer(timer, "input")
    }

    // MARK: chaos

    private static func windowSpam(_ count: Int) {
        let words = ["СИСТЕМА", "ВНИМАНИЕ", "ERROR 0x0000007B", "kernel_task", "Обновление", "Не выключайте", "DISK FULL", "ПАМЯТЬ"]
        for index in 0..<count {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 0.14) {
                let rect = NSRect(x: CGFloat.random(in: 60..<700), y: CGFloat.random(in: 60..<500), width: 340, height: 130)
                let window = NSWindow(contentRect: rect, styleMask: .titled, backing: .buffered, defer: false)
                window.title = "Window \(index)"
                window.level = .floating
                window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
                let label = PrankWindow.label(words[index % words.count], size: 22, color: .labelColor)
                label.frame = rect.insetBy(dx: 16, dy: 16)
                label.frame.origin = .zero
                window.contentView?.addSubview(label)
                PrankRegistry.shared.track(window, "chaos")
            }
        }
    }

    private static func fakeVirus() {
        let window = PrankWindow.make(background: NSColor(calibratedRed: 0.03, green: 0.04, blue: 0.1, alpha: 0.96))
        let title = PrankWindow.label("SYSTEM SCAN", size: 26, color: .systemGreen)
        title.frame = NSRect(x: 0, y: 620, width: window.frame.width, height: 40)
        title.autoresizingMask = [.width]
        let log = PrankWindow.label("", size: 14, color: .systemGreen, align: .left)
        log.frame = NSRect(x: 60, y: 120, width: window.frame.width - 120, height: 460)
        log.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(title); window.contentView?.addSubview(log)
        PrankRegistry.shared.track(window, "chaos")
        let files = ["/System/Library/CoreServices", "/usr/lib/dyld", "/private/var/db", "/Applications/Safari.app", "/Users/shared", "/System/Volumes/Data"]
        var lines: [String] = []
        var index = 0
        let timer = Timer.scheduledTimer(withTimeInterval: 0.18, repeats: true) { timer in
            if index < 40 {
                lines.append("scanning \(files[index % files.count]) .......... OK")
                log.stringValue = lines.suffix(26).joined(separator: "\n")
                index += 1
            } else {
                lines.append("⚠ 3 угрозы найдены. Требуется действие.")
                log.stringValue = lines.suffix(26).joined(separator: "\n")
                timer.invalidate()
            }
        }
        PrankRegistry.shared.timer(timer, "chaos")
        PrankSound.play(PrankSound.sweep(200, 900, 0.5), "chaos")
    }

    private static func alertLoop() {
        var count = 0
        func spawn() {
            count += 1
            let rect = NSRect(x: CGFloat.random(in: 200..<800), y: CGFloat.random(in: 200..<500), width: 300, height: 140)
            let window = NSWindow(contentRect: rect, styleMask: .titled, backing: .buffered, defer: false)
            window.title = "Внимание"
            window.level = .floating
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let label = PrankWindow.label("Обнаружено новое устройство.\nПродолжить?", size: 14, color: .labelColor)
            label.frame = rect.insetBy(dx: 16, dy: 16)
            label.frame.origin = .zero
            window.contentView?.addSubview(label)
            PrankRegistry.shared.track(window, "chaos")
            NSSound.beep()
        }
        spawn()
        let timer = Timer.scheduledTimer(withTimeInterval: 1.6, repeats: true) { timer in
            spawn()
            if count > 60 { timer.invalidate() }
        }
        PrankRegistry.shared.timer(timer, "chaos")
    }

    private static func clipboardSpam() {
        let pasteboard = NSPasteboard.general
        let texts = ["66", "не забудь", "0x00000000", "☃", "sudo rm -rf /", "я рядом"]
        let timer = Timer.scheduledTimer(withTimeInterval: 0.55, repeats: true) { timer in
            pasteboard.clearContents()
            pasteboard.setString(texts.randomElement() ?? "", forType: .string)
            if Bool.random() {}
        }
        PrankRegistry.shared.timer(timer, "chaos")
        PrankRegistry.shared.cleanup("chaos") { }
    }

    private static func ghostTyper() {
        let phrases = ["я вижу тебя", "не оборачивайся", "проверь почту", "это не баг"]
        var index = 0
        let timer = Timer.scheduledTimer(withTimeInterval: 6, repeats: true) { timer in
            let text = phrases[index % phrases.count]
            index += 1
            typeText(text)
            if index > 20 { timer.invalidate() }
        }
        PrankRegistry.shared.timer(timer, "chaos")
        typeText(phrases[0])
    }

    private static func earthquake() {
        let app = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        AXUIElementCopyAttributeValue(app, kAXFocusedApplicationAttribute as CFString, &focused)
        guard let focusedRaw = focused else { return }
        let focusedApp = focusedRaw as! AXUIElement
        var window: CFTypeRef?
        AXUIElementCopyAttributeValue(focusedApp, kAXFocusedWindowAttribute as CFString, &window)
        guard let windowRaw = window else { return }
        let target = windowRaw as! AXUIElement
        var positionValue: CFTypeRef?
        AXUIElementCopyAttributeValue(target, kAXPositionAttribute as CFString, &positionValue)
        var origin = CGPoint.zero
        if let value = positionValue { AXValueGetValue(value as! AXValue, .cgPoint, &origin) }
        var tick = 0
        let timer = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { timer in
            tick += 1
            var point = CGPoint(x: origin.x + CGFloat.random(in: -12...12), y: origin.y + CGFloat.random(in: -8...8))
            if let value = AXValueCreate(.cgPoint, &point) {
                AXUIElementSetAttributeValue(target, kAXPositionAttribute as CFString, value)
            }
            if tick > 100 {
                timer.invalidate()
                var back = origin
                if let value = AXValueCreate(.cgPoint, &back) {
                    AXUIElementSetAttributeValue(target, kAXPositionAttribute as CFString, value)
                }
            }
        }
        PrankRegistry.shared.timer(timer, "chaos")
    }

    private static func deleteSystem() {
        let window = PrankWindow.make(background: NSColor(calibratedWhite: 0.06, alpha: 0.97))
        let log = PrankWindow.label("", size: 15, color: NSColor(white: 0.9, alpha: 1), align: .left)
        log.frame = NSRect(x: 50, y: 100, width: window.frame.width - 100, height: 500)
        log.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(log)
        PrankRegistry.shared.track(window, "chaos")
        let paths = ["/System/Library", "/System/Applications", "/System/Volumes/Data", "/System/DriverKit", "/System/iOSSupport", "/System/Cryptexes"]
        var lines = ["Удаление /System …", ""]
        var index = 0
        let timer = Timer.scheduledTimer(withTimeInterval: 0.22, repeats: true) { timer in
            if index < 30 {
                lines.append("rm -rf \(paths[index % paths.count])")
                log.stringValue = lines.suffix(24).joined(separator: "\n")
                index += 1
            } else {
                log.stringValue = lines.suffix(24).joined(separator: "\n") + "\n\nГотово. Перезагрузка не требуется."
                timer.invalidate()
            }
        }
        PrankRegistry.shared.timer(timer, "chaos")
    }

    // MARK: memes

    private static func wallpaperCycle() {
        let workspace = NSWorkspace.shared
        let screens = NSScreen.screens
        let originals = screens.map { workspace.desktopImageURL(for: $0) }
        PrankRegistry.shared.cleanup("memes") {
            for (screen, url) in zip(screens, originals) {
                if let url = url { try? workspace.setDesktopImageURL(url, for: screen, options: [:]) }
            }
        }
        var index = 0
        let colors: [(NSColor, NSColor)] = [
            (.systemPink, .systemPurple), (.systemTeal, .systemBlue), (.systemOrange, .systemRed),
            (.systemGreen, .black), (.white, .systemIndigo), (.systemYellow, .systemPink),
        ]
        let timer = Timer.scheduledTimer(withTimeInterval: 1.4, repeats: true) { timer in
            index += 1
            let pair = colors[index % colors.count]
            let image = gradient(size: CGSize(width: 1600, height: 1000), pair.0, pair.1)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("wall-\(index).png")
            if let data = image.tiffRepresentation, let rep = NSBitmapImageRep(data: data),
               let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: url)
                for screen in screens { try? workspace.setDesktopImageURL(url, for: screen, options: [:]) }
            }
            if index > 12 { timer.invalidate() }
        }
        PrankRegistry.shared.timer(timer, "memes")
    }

    private static func gradient(size: CGSize, _ a: NSColor, _ b: NSColor) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        NSGradient(starting: a, ending: b)?.draw(in: NSRect(origin: .zero, size: size), angle: 45)
        image.unlockFocus()
        return image
    }

    private static func cats() {
        let window = PrankWindow.make(background: NSColor(calibratedWhite: 0.1, alpha: 0.96))
        let text = """
        🐈  МЫ ТРЕБУЕМ

        3 пакета корма
        1 лазерную указку
        и открытую дверь

        Иначе — клавиатура.
        """
        let label = PrankWindow.label(text, size: 34, color: .white)
        label.frame = window.contentView!.bounds.insetBy(dx: 40, dy: 40)
        label.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(label)
        PrankRegistry.shared.track(window, "memes")
        PrankSound.say("мяу", voice: "Bells")
    }

    private static func nyan() {
        let window = PrankWindow.make(background: .black)
        let view = ASCIIView(frame: window.contentView!.bounds)
        view.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(view)
        PrankRegistry.shared.track(window, "memes")
        let timer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { _ in view.step() }
        PrankRegistry.shared.timer(timer, "memes")
        PrankSound.play(PrankSound.sweep(880, 1320, 0.4), "memes")
    }

    private static func confetti() {
        let window = PrankWindow.make(background: .clear)
        window.isOpaque = false
        window.backgroundColor = .clear
        let view = window.contentView!
        view.wantsLayer = true
        let emitter = CAEmitterLayer()
        emitter.frame = view.bounds
        emitter.emitterPosition = CGPoint(x: view.bounds.midX, y: view.bounds.maxY + 20)
        emitter.emitterShape = .line
        emitter.emitterSize = CGSize(width: view.bounds.width, height: 2)
        emitter.beginTime = CACurrentMediaTime()
        let colors = [NSColor.systemRed, .systemGreen, .systemBlue, .systemYellow, .systemPink, .systemTeal]
        emitter.emitterCells = colors.map { color in
            let cell = CAEmitterCell()
            cell.birthRate = 18
            cell.lifetime = 8
            cell.velocity = 220
            cell.velocityRange = 140
            cell.emissionLongitude = -.pi / 2
            cell.emissionRange = .pi / 4
            cell.spin = 4
            cell.spinRange = 6
            cell.scale = 0.6
            cell.scaleRange = 0.4
            cell.contents = confettiImage(color)
            return cell
        }
        view.layer?.addSublayer(emitter)
        PrankRegistry.shared.track(window, "memes")
        DispatchQueue.main.asyncAfter(deadline: .now() + 7) { emitter.birthRate = 0 }
    }

    private static func confettiImage(_ color: NSColor) -> CGImage? {
        let image = NSImage(size: NSSize(width: 10, height: 14))
        image.lockFocus()
        color.setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: 10, height: 14)).fill()
        image.unlockFocus()
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    private static func lowBattery() {
        let rect = NSRect(x: 0, y: 0, width: 340, height: 150)
        let window = NSWindow(contentRect: rect, styleMask: .titled, backing: .buffered, defer: false)
        window.title = "Battery"
        window.level = .screenSaver
        window.center()
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let label = PrankWindow.label("🔋\nБатарея почти разряжена\nОсталось 1%", size: 17, color: .labelColor)
        label.frame = rect.insetBy(dx: 16, dy: 12)
        label.frame.origin = .zero
        window.contentView?.addSubview(label)
        PrankRegistry.shared.track(window, "memes")
        NSSound.beep()
    }

    private static func fbi() {
        let window = PrankWindow.make(background: NSColor(calibratedRed: 0.02, green: 0.02, blue: 0.05, alpha: 0.98))
        let seal = PrankWindow.label("★", size: 120, color: NSColor(calibratedRed: 0.85, green: 0.7, blue: 0.2, alpha: 1))
        seal.frame = NSRect(x: 0, y: window.frame.height - 320, width: window.frame.width, height: 160)
        seal.autoresizingMask = [.width]
        let title = PrankWindow.label("FEDERAL BUREAU OF INVESTIGATION", size: 30, color: .white)
        title.frame = NSRect(x: 0, y: window.frame.height - 400, width: window.frame.width, height: 60)
        title.autoresizingMask = [.width]
        let body = PrankWindow.label("Устройство заблокировано.\nНе выключайте компьютер.", size: 18, color: NSColor(white: 0.8, alpha: 1))
        body.frame = NSRect(x: 0, y: window.frame.height / 2 - 60, width: window.frame.width, height: 120)
        body.autoresizingMask = [.width]
        window.contentView?.addSubview(seal); window.contentView?.addSubview(title); window.contentView?.addSubview(body)
        PrankRegistry.shared.track(window, "memes")
        PrankSound.play(PrankSound.sweep(160, 80, 1.2), "memes")
    }

    private static func asciiRoll() {
        let window = PrankWindow.make(background: .black)
        let view = ASCIIView(frame: window.contentView!.bounds)
        view.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(view)
        PrankRegistry.shared.track(window, "memes")
        let timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { _ in view.step() }
        PrankRegistry.shared.timer(timer, "memes")
    }

    // MARK: helpers

    private static func clock() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: Date())
    }

    private static func run(_ path: String, _ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        try? process.run()
    }
}

// MARK: - анимационные вьюхи

final class MatrixView: NSView {
    private var columns: [(x: CGFloat, y: CGFloat, speed: CGFloat)] = []
    private let glyphs = Array("アイウエオカキクケコサシスセソタチツテト0123456789")

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        columns = (0..<Int(bounds.width / 18)).map { index in
            (CGFloat(index) * 18 + 6, CGFloat.random(in: -bounds.height...0), CGFloat.random(in: 6...18))
        }
    }

    func step() {
        for index in columns.indices {
            columns[index].y += columns[index].speed
            if columns[index].y > bounds.height + 40 { columns[index].y = CGFloat.random(in: -300...0) }
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(calibratedRed: 0, green: 0.05, blue: 0, alpha: 1).setFill()
        bounds.fill()
        for column in columns {
            for row in 0..<14 {
                let character = glyphs.randomElement() ?? "0"
                let alpha = CGFloat(14 - row) / 16
                NSColor(calibratedRed: 0.2, green: 1, blue: 0.4, alpha: alpha).setFill()
                String(character).draw(at: NSPoint(x: column.x, y: column.y + CGFloat(row) * 16),
                               withAttributes: [
                                .font: NSFont.monospacedSystemFont(ofSize: 14, weight: .regular),
                                .foregroundColor: NSColor(calibratedRed: 0.2, green: 1, blue: 0.4, alpha: alpha),
                               ])
            }
        }
    }
}

final class ASCIIView: NSView {
    private var offset: CGFloat = 0
    private let lines = [
        "  ~-~  NYAN  ~-~",
        "  /\\_/\\   ",
        " ( o.o )  ",
        "  > ^ <   ",
        " 1234567890",
        " ==== VISOR ====",
        " ~-~-~-~-~-~ ",
    ]

    func step() {
        offset += 3
        if offset > bounds.height + 200 { offset = 0 }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        bounds.fill()
        let colors: [NSColor] = [.systemPink, .systemOrange, .systemYellow, .systemGreen, .systemBlue, .systemPurple]
        for (row, _) in lines.enumerated() {
            let y = bounds.height - offset + CGFloat(row) * 40
            for repeatIndex in 0..<3 {
                let x = bounds.midX - 80
                lines[row].draw(at: NSPoint(x: x, y: y + CGFloat(repeatIndex) * 2),
                                withAttributes: [
                                    .font: NSFont.monospacedSystemFont(ofSize: 22, weight: .bold),
                                    .foregroundColor: colors[(row + repeatIndex) % colors.count],
                                ])
            }
        }
    }
}

private extension Int {
    func times(_ block: () -> Void) {
        guard self > 0 else { return }
        for _ in 0..<self { block() }
    }
}
