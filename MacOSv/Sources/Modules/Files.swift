import Foundation
import AppKit
import CryptoKit

/// Файловый модуль. Операции по полю op: list, download, upload, delete,
/// mkdir, chmod, move. Данные чанками по 256 КБ в base64. Ошибки в JSON.
enum Files {
    static let chunkSize = 256 * 1024

    static func run(_ request: [String: Any]) -> [String: Any] {
        guard let op = request["op"] as? String else { return fail("missing op") }
        let path = request["path"] as? String ?? ""
        switch op {
        case "list":     return list(path)
        case "download": return download(path: path, offset: int(request["offset"]), length: int(request["length"]))
        case "upload":   return upload(path: path, offset: int(request["offset"]) ?? 0, base64: request["data"] as? String ?? "")
        case "delete":   return delete(path)
        case "mkdir":    return mkdir(path)
        case "chmod":    return chmod(path, mode: request["mode"] as? String ?? "")
        case "move":     return move(from: path, to: request["dest"] as? String ?? "")
        default:         return fail("unknown op: \(op)")
        }
    }

    // MARK: - list

    static func list(_ path: String) -> [String: Any] {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: path, isDirectory: &isDirectory) else { return fail("not found: \(path)") }
        guard fm.isReadableFile(atPath: path) else { return fail("not readable: \(path)") }

        if !isDirectory.boolValue {
            return ["ok": true, "path": path, "entries": [entry(path)]]
        }
        guard let names = try? fm.contentsOfDirectory(atPath: path) else { return fail("cannot list: \(path)") }
        var entries: [[String: Any]] = []
        for name in names.sorted() {
            let child = path.hasSuffix("/") ? path + name : path + "/" + name
            entries.append(entry(child))
        }
        return ["ok": true, "path": path, "entries": entries]
    }

    private static func entry(_ path: String) -> [String: Any] {
        let fm = FileManager.default
        let name = (path as NSString).lastPathComponent
        var item: [String: Any] = ["name": name, "path": path]
        guard let attrs = try? fm.attributesOfItem(atPath: path) else {
            item["type"] = "unknown"
            return item
        }
        item["size"] = (attrs[.size] as? NSNumber)?.intValue ?? 0
        item["type"] = typeName(attrs[.type] as? FileAttributeType)
        item["perms"] = String(format: "%o", (attrs[.posixPermissions] as? NSNumber)?.intValue ?? 0)
        item["mtime"] = Int((attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)
        return item
    }

    private static func typeName(_ type: FileAttributeType?) -> String {
        switch type {
        case .typeDirectory: return "dir"
        case .typeRegular: return "file"
        case .typeSymbolicLink: return "link"
        default: return "other"
        }
    }

    // MARK: - download

    static func download(path: String, offset: Int?, length: Int?) -> [String: Any] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: path), fm.isReadableFile(atPath: path) else { return fail("not readable: \(path)") }
        guard let handle = FileHandle(forReadingAtPath: path) else { return fail("open failed: \(path)") }
        defer { try? handle.close() }

        let size = (try? fm.attributesOfItem(atPath: path))?[.size] as? Int ?? 0
        let start = max(0, offset ?? 0)
        guard start <= size else { return fail("offset \(start) past eof \(size)") }
        let want = min(length ?? chunkSize, size - start)
        handle.seek(toFileOffset: UInt64(start))
        let data = handle.readData(ofLength: want)

        return [
            "ok": true,
            "path": path,
            "size": size,
            "offset": start,
            "length": data.count,
            "eof": start + data.count >= size,
            "data": data.base64EncodedString(),
        ]
    }

    // MARK: - upload

    static func upload(path: String, offset: Int, base64: String) -> [String: Any] {
        let fm = FileManager.default
        guard let data = Data(base64Encoded: base64) else { return fail("bad base64 chunk") }
        let parent = (path as NSString).deletingLastPathComponent
        if !parent.isEmpty, !fm.isWritableFile(atPath: parent) { return fail("parent not writable: \(parent)") }

        if offset == 0 || !fm.fileExists(atPath: path) {
            guard fm.createFile(atPath: path, contents: nil) else { return fail("cannot create: \(path)") }
        }
        guard let handle = FileHandle(forWritingAtPath: path) else { return fail("open failed: \(path)") }
        defer { try? handle.close() }
        handle.seek(toFileOffset: UInt64(offset))
        handle.write(data)

        let size = (try? fm.attributesOfItem(atPath: path))?[.size] as? Int ?? 0
        return ["ok": true, "path": path, "offset": offset, "written": data.count, "size": size]
    }

    // MARK: - delete / mkdir / chmod / move

    static func delete(_ path: String) -> [String: Any] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: path) else { return fail("not found: \(path)") }
        if trash(URL(fileURLWithPath: path)) { return ["ok": true, "path": path, "to": "trash"] }
        do { try fm.removeItem(atPath: path); return ["ok": true, "path": path, "to": "rm"] }
        catch { return fail("delete failed: \(error.localizedDescription)") }
    }

    private static func trash(_ url: URL) -> Bool {
        let semaphore = DispatchSemaphore(value: 0)
        var success = false
        NSWorkspace.shared.recycle([url]) { _, error in
            success = error == nil
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 5)
        return success && !FileManager.default.fileExists(atPath: url.path)
    }

    static func mkdir(_ path: String) -> [String: Any] {
        let parent = (path as NSString).deletingLastPathComponent
        if !parent.isEmpty, !FileManager.default.isWritableFile(atPath: parent) {
            return fail("parent not writable: \(parent)")
        }
        do {
            try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
            return ["ok": true, "path": path]
        } catch { return fail("mkdir failed: \(error.localizedDescription)") }
    }

    static func chmod(_ path: String, mode: String) -> [String: Any] {
        guard let value = Int(mode, radix: 8) else { return fail("bad mode: \(mode)") }
        do {
            try FileManager.default.setAttributes([.posixPermissions: value], ofItemAtPath: path)
            return ["ok": true, "path": path, "mode": String(format: "%o", value)]
        } catch { return fail("chmod failed: \(error.localizedDescription)") }
    }

    static func move(from source: String, to destination: String) -> [String: Any] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: source) else { return fail("not found: \(source)") }
        let parent = (destination as NSString).deletingLastPathComponent
        if !parent.isEmpty, !fm.isWritableFile(atPath: parent) { return fail("dest not writable: \(parent)") }
        do { try fm.moveItem(atPath: source, toPath: destination); return ["ok": true, "from": source, "to": destination] }
        catch { return fail("move failed: \(error.localizedDescription)") }
    }

    // MARK: - selftest

    /// Round-trip 10 МБ: скачать чанками, вернуть обратно, сверить sha256.
    static func selfTest() -> [String: Any] {
        let fm = FileManager.default
        let dir = NSTemporaryDirectory() + "vzfiles-\(getpid())"
        try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(atPath: dir) }

        let size = 10 * 1024 * 1024
        var payload = Data(count: size)
        payload.withUnsafeMutableBytes { raw in
            if let base = raw.baseAddress { arc4random_buf(base, size) }
        }
        let source = dir + "/source.bin"
        let target = dir + "/target.bin"
        try? payload.write(to: URL(fileURLWithPath: source))

        var reassembled = Data()
        var offset = 0
        while true {
            let reply = download(path: source, offset: offset, length: nil)
            guard let part = Data(base64Encoded: reply["data"] as? String ?? "") else { break }
            reassembled.append(part)
            offset += part.count
            if reply["eof"] as? Bool == true || part.isEmpty { break }
        }

        var writeOffset = 0
        while writeOffset < reassembled.count {
            let end = min(writeOffset + chunkSize, reassembled.count)
            let chunk = reassembled.subdata(in: writeOffset..<end)
            _ = upload(path: target, offset: writeOffset, base64: chunk.base64EncodedString())
            writeOffset = end
        }

        let sourceHash = sha256(source)
        let targetHash = sha256(target)
        return [
            "size": size,
            "downloaded": reassembled.count,
            "source_sha256": sourceHash,
            "target_sha256": targetHash,
            "match": sourceHash == targetHash,
        ]
    }

    private static func sha256(_ path: String) -> String {
        guard let handle = FileHandle(forReadingAtPath: path) else { return "" }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let data = handle.readData(ofLength: 1 << 20)
            if data.isEmpty { break }
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - helpers

    private static func int(_ value: Any?) -> Int? {
        if let value = value as? Int { return value }
        if let value = value as? NSNumber { return value.intValue }
        if let value = value as? String { return Int(value) }
        return nil
    }

    private static func fail(_ message: String) -> [String: Any] { ["error": message] }
}
