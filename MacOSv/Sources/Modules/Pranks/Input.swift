import Foundation
import AppKit
import CoreGraphics
import ApplicationServices

extension Effect {
    // MARK: input

    internal static func clicker(_ times: Int) {
        let timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { timer in
            let point = NSEvent.mouseLocation
            let flipped = NSPoint(x: point.x, y: (NSScreen.main?.frame.height ?? 0) - point.y)
            let source = CGEventSource(stateID: .hidSystemState)
            CGEvent(mouseEventSource: source, mouseType: .leftMouseDown, mouseCursorPosition: flipped, mouseButton: .left)?.post(tap: .cghidEventTap)
            CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: flipped, mouseButton: .left)?.post(tap: .cghidEventTap)
        }
        EffectRegistry.shared.timer(timer, "input")
        EffectRegistry.shared.cleanup("input") { timer.invalidate() }
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(times) * 0.05) { timer.invalidate() }
    }

    internal static func capsdisco() {
        var on = false
        func flip() {
            let down = CGEvent(keyboardEventSource: nil, virtualKey: 57, keyDown: true)
            let up = CGEvent(keyboardEventSource: nil, virtualKey: 57, keyDown: false)
            down?.post(tap: .cghidEventTap); up?.post(tap: .cghidEventTap)
            on.toggle()
        }
        var count = 0
        let timer = Timer.scheduledTimer(withTimeInterval: 0.28, repeats: true) { timer in
            count += 1
            flip()
            if count > 30 { timer.invalidate(); if on { flip(); on = false } }
        }
        EffectRegistry.shared.timer(timer, "input")
        EffectRegistry.shared.cleanup("input") { timer.invalidate(); if on { flip(); on = false } }
    }

    internal static func cursorcircle() {
        let center = CGPoint(x: CGDisplayBounds(CGMainDisplayID()).midX, y: CGDisplayBounds(CGMainDisplayID()).midY)
        var angle = 0.0
        let timer = Timer.scheduledTimer(withTimeInterval: 0.012, repeats: true) { timer in
            angle += 0.09
            CGWarpMouseCursorPosition(CGPoint(x: center.x + cos(angle) * 260, y: center.y + sin(angle) * 200))
            if angle > .pi * 12 { timer.invalidate() }
        }
        EffectRegistry.shared.timer(timer, "input")
    }

    internal static func glitchcursor() {
        let bounds = CGDisplayBounds(CGMainDisplayID())
        let timer = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { timer in
            let point = CGPoint(x: .random(in: bounds.minX..<bounds.maxX), y: .random(in: bounds.minY..<bounds.maxY))
            CGWarpMouseCursorPosition(point)
        }
        EffectRegistry.shared.timer(timer, "input")
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { timer.invalidate() }
    }

    internal static func typeactive(_ text: String) {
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
        EffectRegistry.shared.timer(timer, "input")
    }

}
