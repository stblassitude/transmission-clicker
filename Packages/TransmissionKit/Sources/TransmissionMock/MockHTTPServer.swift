import Foundation
import Network

/// Minimal HTTP/1.1 front end for ``MockDaemon`` that behaves like transmission-daemon's RPC
/// endpoint: Basic authentication (401), the session-id handshake (409) and JSON over POST.
public final class MockHTTPServer: @unchecked Sendable {
    public struct Configuration: Sendable {
        /// Address to listen on; `0.0.0.0` listens on all interfaces (needed for real devices).
        public var host = "127.0.0.1"
        /// Port to listen on; `0` picks a free port (useful in tests).
        public var port: UInt16 = 9091
        public var rpcPath = "/transmission/rpc"
        public var username: String?
        public var password: String?
        /// Artificial delay before every response.
        public var latency: Duration = .zero
        /// Probability (0…1) of answering an RPC request with HTTP 500.
        public var failureRate = 0.0
        /// Print one line per request.
        public var logRequests = false

        public init() {}
    }

    public let daemon: MockDaemon
    public let configuration: Configuration
    private let queue = DispatchQueue(label: "MockHTTPServer")
    private var listener: NWListener?
    private var connections: [ObjectIdentifier: HTTPConnection] = [:]

    public init(daemon: MockDaemon = MockDaemon(), configuration: Configuration = Configuration()) {
        self.daemon = daemon
        self.configuration = configuration
    }

    /// Starts listening and returns the bound port.
    @discardableResult
    public func start() async throws -> UInt16 {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        let port = configuration.port == 0 ? NWEndpoint.Port.any : NWEndpoint.Port(rawValue: configuration.port)!
        let listensOnAll = ["", "0.0.0.0", "::", "*"].contains(configuration.host)
        let listener: NWListener
        if listensOnAll {
            listener = try NWListener(using: parameters, on: port)
        } else {
            parameters.requiredLocalEndpoint = .hostPort(host: NWEndpoint.Host(configuration.host), port: port)
            listener = try NWListener(using: parameters)
        }
        self.listener = listener

        let once = ResumeOnce()
        return try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    once.run { continuation.resume(returning: listener.port?.rawValue ?? 0) }
                case .failed(let error):
                    once.run { continuation.resume(throwing: error) }
                case .cancelled:
                    once.run { continuation.resume(throwing: CancellationError()) }
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.accept(connection)
            }
            listener.start(queue: queue)
        }
    }

    public func stop() {
        queue.sync {
            listener?.cancel()
            listener = nil
            for connection in connections.values { connection.cancel() }
            connections.removeAll()
        }
    }

    private func accept(_ nwConnection: NWConnection) {
        let connection = HTTPConnection(connection: nwConnection, queue: queue) { [weak self] request in
            self?.respond(to: request) ?? HTTPResponse(status: 503, reason: "Service Unavailable")
        }
        let id = ObjectIdentifier(connection)
        connection.onClose = { [weak self] in self?.connections[id] = nil }
        connections[id] = connection
        connection.start(latency: configuration.latency)
    }

    func respond(to request: HTTPRequest) -> HTTPResponse {
        let path = request.path.split(separator: "?", maxSplits: 1).first.map(String.init) ?? request.path
        guard path == configuration.rpcPath || path == configuration.rpcPath + "/" else {
            log(request, status: 404)
            return HTTPResponse(status: 404, reason: "Not Found", body: Data("<h1>404: Not Found</h1>".utf8))
        }

        if let username = configuration.username {
            let expected = "Basic " + Data("\(username):\(configuration.password ?? "")".utf8).base64EncodedString()
            guard request.headers["authorization"] == expected else {
                log(request, status: 401)
                return HTTPResponse(
                    status: 401, reason: "Unauthorized",
                    headers: [("WWW-Authenticate", "Basic realm=\"Transmission\"")],
                    body: Data("<h1>401: Unauthorized</h1>Unauthorized User".utf8)
                )
            }
        }

        let sessionID = daemon.sessionID()
        guard request.headers["x-transmission-session-id"] == sessionID else {
            log(request, status: 409)
            return HTTPResponse(
                status: 409, reason: "Conflict",
                headers: [("X-Transmission-Session-Id", sessionID)],
                body: Data("<h1>409: Conflict</h1><p>Your request had an invalid session-id header.</p><p><code>X-Transmission-Session-Id: \(sessionID)</code></p>".utf8)
            )
        }

        guard request.method == "POST" else {
            log(request, status: 405)
            return HTTPResponse(status: 405, reason: "Method Not Allowed")
        }

        if configuration.failureRate > 0, Double.random(in: 0..<1) < configuration.failureRate {
            log(request, status: 500, detail: "(injected failure)")
            return HTTPResponse(status: 500, reason: "Internal Server Error")
        }

        let (body, method) = daemon.handle(requestBody: request.body)
        log(request, status: 200, detail: method ?? "(invalid request)")
        return HTTPResponse(status: 200, reason: "OK", headers: [("Content-Type", "application/json; charset=UTF-8")], body: body)
    }

    private func log(_ request: HTTPRequest, status: Int, detail: String = "") {
        guard configuration.logRequests else { return }
        let time = Date().formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits))
        print("\(time) \(request.method) \(request.path) → \(status) \(detail)")
    }
}

/// Resumes a continuation at most once, from any thread.
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false

    func run(_ body: () -> Void) {
        lock.lock()
        let first = !done
        done = true
        lock.unlock()
        if first { body() }
    }
}

// MARK: - HTTP plumbing

struct HTTPRequest: Sendable {
    var method: String
    var path: String
    /// Header names are lower-cased.
    var headers: [String: String]
    var body: Data
}

struct HTTPResponse: Sendable {
    var status: Int
    var reason: String
    var headers: [(String, String)] = []
    var body = Data()

    func serialized() -> Data {
        var head = "HTTP/1.1 \(status) \(reason)\r\n"
        for (name, value) in headers { head += "\(name): \(value)\r\n" }
        if !headers.contains(where: { $0.0.lowercased() == "content-type" }) {
            head += "Content-Type: text/html; charset=UTF-8\r\n"
        }
        head += "Server: Transmission (mock)\r\nContent-Length: \(body.count)\r\n\r\n"
        return Data(head.utf8) + body
    }
}

/// One keep-alive TCP connection. All methods run on the server's queue.
final class HTTPConnection: @unchecked Sendable {
    private let connection: NWConnection
    private let queue: DispatchQueue
    private let handler: (HTTPRequest) -> HTTPResponse
    private var buffer = Data()
    private var latency: Duration = .zero
    var onClose: (() -> Void)?

    init(connection: NWConnection, queue: DispatchQueue, handler: @escaping (HTTPRequest) -> HTTPResponse) {
        self.connection = connection
        self.queue = queue
        self.handler = handler
    }

    func start(latency: Duration) {
        self.latency = latency
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled: self?.close()
            default: break
            }
        }
        connection.start(queue: queue)
        receive()
    }

    func cancel() {
        connection.cancel()
    }

    private func close() {
        connection.stateUpdateHandler = nil
        onClose?()
        onClose = nil
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                self.buffer.append(data)
                self.processBuffer()
            }
            if isComplete || error != nil {
                self.connection.cancel()
            } else {
                self.receive()
            }
        }
    }

    private func processBuffer() {
        while let request = nextRequest() {
            let response = handler(request).serialized()
            if latency > .zero {
                let (seconds, attoseconds) = latency.components
                let delay = Double(seconds) + Double(attoseconds) / 1e18
                queue.asyncAfter(deadline: .now() + delay) { [connection] in
                    connection.send(content: response, completion: .contentProcessed { _ in })
                }
            } else {
                connection.send(content: response, completion: .contentProcessed { _ in })
            }
        }
    }

    /// Parses and removes one complete request from the buffer, if available.
    private func nextRequest() -> HTTPRequest? {
        let separator = Data("\r\n\r\n".utf8)
        guard let headerEnd = buffer.range(of: separator) else { return nil }
        let headerText = String(decoding: buffer[buffer.startIndex..<headerEnd.lowerBound], as: UTF8.self)
        var lines = headerText.components(separatedBy: "\r\n")
        let requestLine = lines.removeFirst().split(separator: " ")
        guard requestLine.count >= 2 else {
            buffer.removeAll()
            return nil
        }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            headers[name] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let length = Int(headers["content-length"] ?? "0") ?? 0
        let bodyStart = headerEnd.upperBound
        guard buffer.distance(from: bodyStart, to: buffer.endIndex) >= length else { return nil }
        let bodyEnd = buffer.index(bodyStart, offsetBy: length)
        let body = Data(buffer[bodyStart..<bodyEnd])
        buffer = Data(buffer[bodyEnd...])
        return HTTPRequest(method: String(requestLine[0]), path: String(requestLine[1]), headers: headers, body: body)
    }
}
