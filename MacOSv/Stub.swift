import Foundation
import Network

// Мини-стаб C2. args: <port> <mode> [resultCode]
// modes: 500 (poll->500), hold (poll держит 25с -> 204), ok (poll->204)
let args = CommandLine.arguments
let port = NWEndpoint.Port(rawValue: UInt16(args[1])!)!
let mode = args[2]
let resultCode = args.count > 3 ? Int(args[3])! : 200

let queue = DispatchQueue(label: "stub.server")
let listener = try! NWListener(using: .tcp, on: port)
listener.newConnectionHandler = { connection in
    connection.start(queue: queue)
    serve(connection)
}
listener.start(queue: queue)
FileHandle.standardError.write("stub :\(port) mode=\(mode) ready\n".data(using: .utf8)!)
dispatchMain()

func serve(_ connection: NWConnection) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { data, _, _, error in
        guard let data = data, error == nil, let line = String(data: data, encoding: .utf8)?
            .split(separator: "\r\n").first else { connection.cancel(); return }
        let parts = line.split(separator: " ")
        let method = parts.count > 0 ? String(parts[0]) : "GET"
        let path = parts.count > 1 ? String(parts[1]) : "/"

        let response: String
        if path.hasPrefix("/poll") {
            if mode == "500" {
                response = "HTTP/1.1 500 Internal Server Error\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
            } else if mode == "hold" {
                Thread.sleep(forTimeInterval: 25)
                response = "HTTP/1.1 204 No Content\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
            } else {
                response = "HTTP/1.1 204 No Content\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
            }
        } else if method == "POST" {
            let body = resultCode == 200 ? "ok" : ""
            response = "HTTP/1.1 \(resultCode) X\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
        } else {
            response = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: close\r\n\r\nhi"
        }
        connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
    }
}
