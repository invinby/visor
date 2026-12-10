import Foundation
import IOKit
import Darwin

/// Железный идентификатор платформы (IOPlatformUUID) — основа per-device ключа.
enum Hardware {
    static func uuid() -> String {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard service != 0 else { return fallback() }
        defer { IOObjectRelease(service) }
        let property = IORegistryEntryCreateCFProperty(
            service, "IOPlatformUUID" as CFString, kCFAllocatorDefault, 0)
        guard let value = property?.takeRetainedValue() as? String, !value.isEmpty else {
            return fallback()
        }
        return value.uppercased()
    }

    static func chip() -> String {
        var size = 0
        if sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0) == 0, size > 0 {
            var bytes = [UInt8](repeating: 0, count: size)
            if sysctlbyname("machdep.cpu.brand_string", &bytes, &size, nil, 0) == 0 {
                let text = String(decoding: bytes.prefix(while: { $0 != 0 }), as: UTF8.self)
                if !text.isEmpty { return text }
            }
        }
        var machine = utsname()
        uname(&machine)
        return withUnsafeBytes(of: machine.machine) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
    }

    static func hostname() -> String {        var name = ProcessInfo.processInfo.hostName
        if name.hasSuffix(".local") { name = String(name.dropLast(6)) }
        return name.isEmpty ? "mac" : name
    }

    private static func fallback() -> String {
        var uuid = [UInt8](repeating: 0, count: 16)
        var result = uuid_t(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
        if gethostuuid(&result, nil) == 0 {
            withUnsafeBytes(of: result) { raw in
                for i in 0..<16 { uuid[i] = raw[i] }
            }
            return uuid.map { String(format: "%02X", $0) }.joined()
        }
        return "UNKNOWN-HARDWARE-UUID"
    }
}
