import Foundation
import AppKit
import AudioToolbox

// Sound-эффекты (extension Effect).
extension Effect {
    // MARK: sound

    static func siren() {
        var samples: [Int16] = []
        for _ in 0..<3 { samples += EffectSound.sweep(520, 1500, 0.55); samples += EffectSound.sweep(1500, 520, 0.55) }
        EffectSound.play(samples, "sound")
    }

    static func scream() {
        let s = EffectSound.sweep(280, 1900, 0.85)
        let n = EffectSound.noise(0.85, amp: 0.35)
        EffectSound.play(zip(s, n).map { Int16(($0 / 2) + ($1 / 3)) }, "sound")
    }

    static func morse() {
        var samples: [Int16] = []
        let pattern = ".-^-.-.-.-^..-^.-.^.-..^..^--.-"
        for (index, ch) in pattern.enumerated() {
            let unit = 0.09
            switch ch {
            case "-": samples += EffectSound.sweep(760, 760, unit * 3)
            case ".": samples += EffectSound.sweep(760, 760, unit)
            default: break
            }
            if index < pattern.count {}
            samples += EffectSound.sweep(0.001, 0.001, unit)
        }
        EffectSound.play(samples, "sound")
    }

    static func fart() {
        var samples: [Int16] = []
        for _ in 0..<7 {
            samples += EffectSound.synth(duration: 0.12) { t in sin(2 * .pi * (90 - t * 60) * t) * (1 - t / 0.12) }
        }
        EffectSound.play(samples, "sound")
    }

    static func setVolume(_ value: Float) {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var level = value
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil,
                                   UInt32(MemoryLayout<Float>.size), &level)
    }

    static func getVolume() -> Float {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var level: Float = 0.5
        var size = UInt32(MemoryLayout<Float>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &level)
        return level
    }

    static func volumeJump() {
        let original = getVolume()
        EffectRegistry.shared.cleanup("sound") { setVolume(original) }
        var step = 0
        let timer = Timer.scheduledTimer(withTimeInterval: 0.16, repeats: true) { timer in
            step += 1
            setVolume((step % 4 < 2) ? 1 : 0)
            if step > 24 { timer.invalidate(); setVolume(original) }
        }
        EffectRegistry.shared.timer(timer, "sound")
    }

    static func pisk() {
        var samples: [Int16] = []
        for index in 0..<8 {
            let high = 1800.0 + Double(index) * 240
            samples += EffectSound.sweep(high, high, 0.06)
            samples += EffectSound.sweep(0.001, 0.001, 0.04)
        }
        EffectSound.play(samples, "sound")
    }

}
