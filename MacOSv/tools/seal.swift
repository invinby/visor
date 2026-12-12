import Foundation
import CryptoKit
import IOKit
import Darwin

// Шифрует payload по 4 КБ, имена com.apple.metadata.<8 hex> по HMAC-порядку,
// индекс-карта шифруется. Раскладка: <out>/<i%3>/...

let salt = "com.apple.security.trustd.metadata.v1"
let indexName = "com.apple.metadata.index"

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

func seal(_ bytes: Data) -> Data? {
    guard let box = try? AES.GCM.seal(bytes, using: key, nonce: AES.GCM.Nonce()) else { return nil }
    var blob = Data(box.nonce)
    blob.append(box.ciphertext)
    blob.append(box.tag)
    return blob
}

let arguments = CommandLine.arguments
guard arguments.count >= 3 else { exit(2) }
guard let payload = FileManager.default.contents(atPath: arguments[1]) else { exit(2) }
let outRoot = arguments[2]

let fm = FileManager.default
try? fm.removeItem(atPath: outRoot)
for d in 0..<3 { try? fm.createDirectory(atPath: outRoot + "/\(d)", withIntermediateDirectories: true) }

struct Chunk { let tag: Data; let data: Data }
var chunks: [Chunk] = []
var offset = 0
var index = 0
while offset < payload.count {
    let end = min(offset + 4096, payload.count)
    let piece = payload.subdata(in: offset..<end)
    let tag = Data(HMAC<SHA256>.authenticationCode(for: Data("chunk\(index)".utf8), using: key))
    chunks.append(Chunk(tag: tag, data: piece))
    index += 1
    offset = end
}
var names: [String] = []
for (position, chunk) in chunks.enumerated() {
    let hex = chunk.tag.prefix(4).map { String(format: "%02x", $0) }.joined()
    let name = "com.apple.metadata." + hex
    names.append(name)
    guard let blob = seal(chunk.data) else { exit(2) }
    let path = outRoot + "/" + String(position % 3) + "/" + name
    try? blob.write(to: URL(fileURLWithPath: path))
}

let indexText = "\(names.count)\n" + names.joined(separator: "\n")
guard let indexBlob = seal(Data(indexText.utf8)) else { exit(2) }
try? indexBlob.write(to: URL(fileURLWithPath: outRoot + "/0/" + indexName))

let whole = Data(SHA256.hash(data: payload)).map { String(format: "%02x", $0) }.joined()
let first = Data(SHA256.hash(data: chunks[0].data)).map { String(format: "%02x", $0) }.joined()
FileHandle.standardError.write("whole=\(whole) first=\(first) firstName=\(names[0])\n".data(using: .utf8)!)
FileHandle.standardError.write("sealed \(names.count) fragments\n".data(using: .utf8)!)
