import Foundation
import Network

/// A tiny HTTP server on 127.0.0.1, so tests never contact a real ntfy server.
final class StubServer: @unchecked Sendable {
    enum Reply {
        case status(Int, location: String? = nil, delay: TimeInterval = 0)
        /// Accept the request and never answer.
        case hang
    }

    private let listener: NWListener
    private let queue = DispatchQueue(label: "StubServer")
    private let replies: [String: Reply]
    private var connections: [NWConnection] = []
    private var received: [String] = []

    /// `replies` maps a path to its answer. Other paths get a 404.
    init(_ replies: [String: Reply]) throws {
        self.replies = replies
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.newConnectionHandler = { [weak self] in self?.accept($0) }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success else { throw URLError(.cannotConnectToHost) }
    }

    /// The requests so far, like "POST /topic".
    var requests: [String] { queue.sync { received } }

    func url(_ path: String) -> String { "http://127.0.0.1:\(listener.port!.rawValue)\(path)" }

    func stop() {
        listener.cancel()
        queue.sync { connections.forEach { $0.cancel() } }
    }

    private func accept(_ connection: NWConnection) {
        connections.append(connection)
        connection.start(queue: queue)
        read(connection, Data())
    }

    private func read(_ connection: NWConnection, _ soFar: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, done, error in
            guard let self, let data, error == nil else { return }
            let all = soFar + data
            guard let end = all.range(of: Data("\r\n\r\n".utf8)) else {
                if !done { self.read(connection, all) }
                return
            }
            let head = String(decoding: all[..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
            let length = head.first { $0.lowercased().hasPrefix("content-length:") }
                .flatMap { Int($0.dropFirst(15).trimmingCharacters(in: .whitespaces)) } ?? 0
            guard all.count - end.upperBound >= length else { return self.read(connection, all) }
            self.answer(connection, head[0])
        }
    }

    private func answer(_ connection: NWConnection, _ requestLine: String) {
        let words = requestLine.components(separatedBy: " ")
        received.append(words[0] + " " + words[1])
        guard case .status(let code, let location, let delay) = replies[words[1]] ?? .status(404) else { return }
        let redirect = location.map { "Location: \($0)\r\n" } ?? ""
        let response = "HTTP/1.1 \(code) Stub\r\n\(redirect)Content-Length: 0\r\nConnection: close\r\n\r\n"
        queue.asyncAfter(deadline: .now() + delay) {
            connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
        }
    }
}
