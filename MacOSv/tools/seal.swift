import Foundation
import CryptoKit
import IOKit
import Darwin

// Шифрует payload по 4 КБ и раскладывает куски в staging: <out>/<i%4>/libcache-%04d.

let salt = "visor-frag-v1"
let base = "libcache"

func hardwareUUID() -> String {
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
    guard service != 0 else { return "unknown" }
    defer { IOObjectRelease(service) }
    let property = IORegistryEntryCreateCFProperty(service, "IOPlatformUUID" as CFString, kCFAllocatorDefault, 0)
    return (property?.takeRetainedValue() as? String)?.uppercased() ?? "unknown"
}

var material = Data(hardwareUUID().utf8)
material.append(Data(salt.utf8))
let key = SymmetricKey(data: Data(SHA256.hash(data: material)))

let arguments = CommandLine.arguments
guard arguments.count >= 3 else {
    FileHandle.standardError.write("usage: seal <payload> <outdir>\n".data(using: .utf8)!)
    exit(2)
}
let payloadPath = arguments[1]
let outRoot = arguments[2]

guard let payload = FileManager.default.contents(atPath: payloadPath) else { exit(2) }

let fm = FileManager.default
try? fm.removeItem(atPath: outRoot)
for d in 0..<4 { try? fm.createDirectory(atPath: outRoot + "/\(d)", withIntermediateDirectories: true) }

let size = 4096
var index = 0
var offset = 0
while offset < payload.count {
    let end = min(offset + size, payload.count)
    let chunk = payload.subdata(in: offset..<end)
    guard let box = try? AES.GCM.seal(chunk, using: key, nonce: AES.GCM.Nonce()) else { exit(2) }
    var blob = Data(box.nonce)
    blob.append(box.ciphertext)
    blob.append(box.tag)
    let path = outRoot + "/" + String(index % 4) + "/" + base + "-" + String(format: "%04d", index)
    try? blob.write(to: URL(fileURLWithPath: path))
    index += 1
    offset = end
}

FileHandle.standardError.write("sealed \(index) chunks\n".data(using: .utf8)!)
