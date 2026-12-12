import Foundation
import AppKit
import ApplicationServices
import CoreGraphics

/// Блокировка клавиатуры/тачпада через CGEventTap (swallow всех событий).
/// Автоснятие по таймауту, восстановление при отвале tap.
final class InputLock {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var watchdog: Timer?
    private var timeout: Timer?
    private var minutes = 5
    private(set) var isActive = false
    private var sawEvent = false
    var onAutoRelease: (() -> Void)?

    private func onMain(_ block: () -> String?) -> String? {
        if Thread.isMainThread { return block() }
        var result: String?
        DispatchQueue.main.sync { result = block() }
        return result
    }

    func engage(minutes: Int) -> String? {
        onMain { self.engageMain(minutes: minutes) }
    }

    func disengage() {
        _ = onMain { self.stop(); return nil }
    }

    func noteEvent() {
        if !sawEvent { sawEvent = true; Log.info("inputlock: swallowing events") }
    }

    func reEnable() {
        if let tap = tap { CGEvent.tapEnable(tap: tap, enable: true) }
    }

    private func engageMain(minutes: Int) -> String? {
        if isActive { return nil }
        guard AXIsProcessTrusted() else {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
            return "no_accessibility"
        }
        self.minutes = minutes
        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: ~CGEventMask(0),
            callback: inputLockCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return "tap_failed" }
        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        isActive = true
        sawEvent = false
        Log.info("inputlock: engaged minutes=\(minutes) (0=inf)")

        let watchdog = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.heal() }
        RunLoop.main.add(watchdog, forMode: .common)
        self.watchdog = watchdog

        if minutes > 0 {
            let timer = Timer(timeInterval: Double(minutes) * 60, repeats: false) { [weak self] _ in
                guard let self = self else { return }
                Log.warn("inputlock: auto-released")
                self.stop()
                self.onAutoRelease?()
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timeout = timer
        }
        return nil
    }

    private func heal() {
        guard let tap = tap else { return }
        if CGEvent.tapIsEnabled(tap: tap) { return }
        CGEvent.tapEnable(tap: tap, enable: true)
        if CGEvent.tapIsEnabled(tap: tap) { return }
        Log.warn("inputlock: tap lost, recreating")
        // tap окончательно отвалился — пересоздаём
        let minutes = self.minutes
        stop()
        _ = engageMain(minutes: minutes)
    }

    private func stop() {
        if isActive { Log.info("inputlock: released") }
        watchdog?.invalidate(); watchdog = nil
        timeout?.invalidate(); timeout = nil
        if let source = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap = tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        source = nil
        tap = nil
        isActive = false
    }
}

private func inputLockCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    if let refcon = refcon {
        let lock = Unmanaged<InputLock>.fromOpaque(refcon).takeUnretainedValue()
        lock.noteEvent()
    }
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let refcon = refcon { Unmanaged<InputLock>.fromOpaque(refcon).takeUnretainedValue().reEnable() }
        return Unmanaged.passUnretained(event)
    }
    return nil // проглатываем всё
}
