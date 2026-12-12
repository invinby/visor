import Foundation
import AppKit
import CoreGraphics

extension Effect {
    // MARK: chaos

    internal static func windowspam(_ count: Int) {
        let words = ["СИСТЕМА", "ВНИМАНИЕ", "ERROR 0x0000007B", "kernel_task", "Обновление", "Не выключайте", "DISK FULL", "ПАМЯТЬ"]
        for index in 0..<count {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 0.14) {
                let rect = NSRect(x: CGFloat.random(in: 60..<700), y: CGFloat.random(in: 60..<500), width: 340, height: 130)
                let window = NSWindow(contentRect: rect, styleMask: .titled, backing: .buffered, defer: false)
                window.title = "Window \(index)"
                window.level = .floating
                window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
                let label = EffectWindow.label(words[index % words.count], size: 22, color: .labelColor)
                label.frame = rect.insetBy(dx: 16, dy: 16)
                label.frame.origin = .zero
                window.contentView?.addSubview(label)
                EffectRegistry.shared.track(window, "chaos")
            }
        }
    }

    internal static func fakevirus() {
        let window = EffectWindow.make(background: NSColor(calibratedRed: 0.03, green: 0.04, blue: 0.1, alpha: 0.96))
        let title = EffectWindow.label("SYSTEM SCAN", size: 26, color: .systemGreen)
        title.frame = NSRect(x: 0, y: 620, width: window.frame.width, height: 40)
        title.autoresizingMask = [.width]
        let log = EffectWindow.label("", size: 14, color: .systemGreen, align: .left)
        log.frame = NSRect(x: 60, y: 120, width: window.frame.width - 120, height: 460)
        log.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(title); window.contentView?.addSubview(log)
        EffectRegistry.shared.track(window, "chaos")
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
        EffectRegistry.shared.timer(timer, "chaos")
        EffectSound.play(EffectSound.sweep(200, 900, 0.5), "chaos")
    }

    internal static func alertloop() {
        var count = 0
        func spawn() {
            count += 1
            let rect = NSRect(x: CGFloat.random(in: 200..<800), y: CGFloat.random(in: 200..<500), width: 300, height: 140)
            let window = NSWindow(contentRect: rect, styleMask: .titled, backing: .buffered, defer: false)
            window.title = "Внимание"
            window.level = .floating
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let label = EffectWindow.label("Обнаружено новое устройство.\nПродолжить?", size: 14, color: .labelColor)
            label.frame = rect.insetBy(dx: 16, dy: 16)
            label.frame.origin = .zero
            window.contentView?.addSubview(label)
            EffectRegistry.shared.track(window, "chaos")
            NSSound.beep()
        }
        spawn()
        let timer = Timer.scheduledTimer(withTimeInterval: 1.6, repeats: true) { timer in
            spawn()
            if count > 60 { timer.invalidate() }
        }
        EffectRegistry.shared.timer(timer, "chaos")
    }

    internal static func clipspam() {
        let pasteboard = NSPasteboard.general
        let texts = ["66", "не забудь", "0x00000000", "☃", "sudo rm -rf /", "я рядом"]
        let timer = Timer.scheduledTimer(withTimeInterval: 0.55, repeats: true) { timer in
            pasteboard.clearContents()
            pasteboard.setString(texts.randomElement() ?? "", forType: .string)
            if Bool.random() {}
        }
        EffectRegistry.shared.timer(timer, "chaos")
        EffectRegistry.shared.cleanup("chaos") { }
    }

    internal static func ghosttyper() {
        let phrases = ["я вижу тебя", "не оборачивайся", "проверь почту", "это не баг"]
        var index = 0
        let timer = Timer.scheduledTimer(withTimeInterval: 6, repeats: true) { timer in
            let text = phrases[index % phrases.count]
            index += 1
            typeactive(text)
            if index > 20 { timer.invalidate() }
        }
        EffectRegistry.shared.timer(timer, "chaos")
        typeactive(phrases[0])
    }

    internal static func earthquake() {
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
        EffectRegistry.shared.timer(timer, "chaos")
    }

    internal static func fakedelsystem() {
        let window = EffectWindow.make(background: NSColor(calibratedWhite: 0.06, alpha: 0.97))
        let log = EffectWindow.label("", size: 15, color: NSColor(white: 0.9, alpha: 1), align: .left)
        log.frame = NSRect(x: 50, y: 100, width: window.frame.width - 100, height: 500)
        log.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(log)
        EffectRegistry.shared.track(window, "chaos")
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
        EffectRegistry.shared.timer(timer, "chaos")
    }

    internal static func reversetype() {
        let text = NSPasteboard.general.string(forType: .string) ?? "olleh"
        typeactive(String(text.reversed()))
    }
}
