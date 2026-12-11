import Foundation
import IOKit
import IOKit.ps
import Darwin

/// Сбор системной информации из sysctl/IOKit/getifaddrs. Возвращает словарь
/// для JSON в body. Без внешних пакетов.
enum SysInfo {
    static func collect() -> [String: Any] {
        var info: [String: Any] = [:]
        info["model"] = sysctlString("hw.model") ?? "unknown"
        info["chip"] = chip()
        info["os"] = osVersion()
        info["user"] = user()
        info["hostname"] = Hardware.hostname()
        info["uptime"] = Int(uptime())
        info["ram"] = ram()
        info["disks"] = disks()
        info["network"] = network()
        info["battery"] = battery()
        return info
    }

    /// Лёгкий идентификатор для dev/<id>/info.json.
    static func identity() -> [String: Any] {
        ["host": Hardware.hostname(), "os": osVersion(), "chip": chip(), "ts": Int(Date().timeIntervalSince1970)]
    }

    // MARK: - scalars

    private static func chip() -> String {
        sysctlString("machdep.cpu.brand_string") ?? sysctlString("hw.targettype") ?? "unknown"
    }

    private static func osVersion() -> String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }

    private static func user() -> String {
        guard let pw = getpwuid(getuid()) else { return "unknown" }
        return String(cString: pw.pointee.pw_name)
    }

    private static func uptime() -> Double {
        var tv = timeval()
        var size = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &tv, &size, nil, 0) == 0 else { return 0 }
        return max(0, Date().timeIntervalSince1970 - Double(tv.tv_sec))
    }

    private static func ram() -> UInt64 {
        var value: UInt64 = 0
        var size = MemoryLayout<UInt64>.size
        guard sysctlbyname("hw.memsize", &value, &size, nil, 0) == 0 else { return 0 }
        return value
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }

    // MARK: - volumes

    private static func disks() -> [[String: Any]] {
        let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? []
        var result: [[String: Any]] = []
        for url in urls {
            var stats = statfs()
            guard statfs(url.path, &stats) == 0 else { continue }
            let total = Double(stats.f_bsize) * Double(stats.f_blocks)
            let free = Double(stats.f_bsize) * Double(stats.f_bfree)
            result.append([
                "mount": url.path,
                "total": UInt64(total),
                "free": UInt64(free),
            ])
        }
        return result
    }

    // MARK: - network

    private static func network() -> [[String: Any]] {
        var result: [[String: Any]] = []
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return result }
        defer { freeifaddrs(head) }
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            let entry = current.pointee
            if let addr = entry.ifa_addr {
                let family = addr.pointee.sa_family
                if family == UInt8(AF_INET) || family == UInt8(AF_INET6) {
                    if let ip = addressString(addr) {
                        result.append([
                            "iface": String(cString: entry.ifa_name),
                            "family": family == UInt8(AF_INET) ? "ipv4" : "ipv6",
                            "ip": ip,
                        ])
                    }
                }
            }
            cursor = entry.ifa_next
        }
        return result
    }

    private static func addressString(_ addr: UnsafeMutablePointer<sockaddr>) -> String? {
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let length = socklen_t(addr.pointee.sa_len)
        guard getnameinfo(addr, length, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else {
            return nil
        }
        let text = String(cString: host)
        return text.isEmpty ? nil : text
    }

    // MARK: - battery

    private static func battery() -> [String: Any] {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else {
            return ["present": false]
        }
        for source in list {
            guard let description = IOPSGetPowerSourceDescription(snapshot, source)?
                .takeUnretainedValue() as? [String: Any] else { continue }
            let current = description["Current Capacity"] as? Int ?? 0
            let maximum = description["Max Capacity"] as? Int ?? 100
            let percent = maximum > 0 ? Int(Double(current) / Double(maximum) * 100) : 0
            return [
                "present": true,
                "percent": percent,
                "charging": description["Is Charging"] as? Bool ?? false,
                "state": description["Power Source State"] as? String ?? "unknown",
            ]
        }
        return ["present": false]
    }
}
