import Foundation

/// Low-level client for the classic Transmission RPC protocol
/// (`{"method": …, "arguments": …, "tag": …}` over HTTP POST).
///
/// Handles the `X-Transmission-Session-Id` handshake (HTTP 409) and Basic authentication.
/// Typed convenience methods live in `TransmissionClient+Methods.swift`.
public actor TransmissionClient {
    public static let sessionIDHeader = "X-Transmission-Session-Id"

    public nonisolated let configuration: ServerConfiguration
    private let urlSession: URLSession
    private var sessionID: String?
    private var nextTag = 1

    public init(configuration: ServerConfiguration) {
        self.configuration = configuration
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = configuration.timeout
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpShouldSetCookies = false
        self.urlSession = URLSession(configuration: config)
    }

    deinit {
        urlSession.invalidateAndCancel()
    }

    /// Performs one RPC call and decodes its `arguments` object as `Result`.
    public func call<Arguments: Encodable & Sendable, Result: Decodable & Sendable>(
        _ method: String,
        arguments: Arguments,
        as resultType: Result.Type = Result.self
    ) async throws -> Result {
        guard let url = configuration.url else { throw TransmissionError.invalidURL }
        let tag = nextTag
        nextTag += 1

        let body: Data
        do {
            body = try JSONEncoder().encode(RPCRequest(method: method, arguments: arguments, tag: tag))
        } catch {
            throw TransmissionError.invalidResponse("could not encode request: \(error)")
        }

        // One retry is needed for the session-id handshake; allow one more in case the daemon
        // restarted between the two requests.
        for _ in 0..<3 {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if let sessionID {
                request.setValue(sessionID, forHTTPHeaderField: Self.sessionIDHeader)
            }
            if let authorization = configuration.basicAuthorization {
                request.setValue(authorization, forHTTPHeaderField: "Authorization")
            }

            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await urlSession.data(for: request)
            } catch {
                if Task.isCancelled { throw CancellationError() }
                throw TransmissionError.transport(error.localizedDescription)
            }
            guard let http = response as? HTTPURLResponse else {
                throw TransmissionError.invalidResponse("not an HTTP response")
            }

            switch http.statusCode {
            case 200..<300:
                return try Self.decode(data, as: Result.self)
            case 409:
                guard let newID = http.value(forHTTPHeaderField: Self.sessionIDHeader), !newID.isEmpty else {
                    throw TransmissionError.sessionHandshakeFailed
                }
                sessionID = newID
            case 401:
                throw TransmissionError.unauthorized
            case 403:
                throw TransmissionError.forbidden
            default:
                throw TransmissionError.httpStatus(http.statusCode)
            }
        }
        throw TransmissionError.sessionHandshakeFailed
    }

    /// Performs an RPC call without arguments.
    public func call<Result: Decodable & Sendable>(
        _ method: String,
        as resultType: Result.Type = Result.self
    ) async throws -> Result {
        try await call(method, arguments: NoArguments(), as: resultType)
    }

    static func decode<Result: Decodable>(_ data: Data, as type: Result.Type) throws -> Result {
        let decoder = JSONDecoder()
        // Check `result` first: failed calls often carry arguments that do not match `Result`.
        let status: RPCStatus
        do {
            status = try decoder.decode(RPCStatus.self, from: data)
        } catch {
            throw TransmissionError.invalidResponse("not a Transmission RPC response")
        }
        guard status.result == "success" else {
            throw TransmissionError.rpcFailure(status.result)
        }
        do {
            let envelope = try decoder.decode(RPCResponse<Result>.self, from: data)
            if let arguments = envelope.arguments {
                return arguments
            }
            return try decoder.decode(Result.self, from: Data("{}".utf8))
        } catch let error as DecodingError {
            throw TransmissionError.invalidResponse(error.shortDescription)
        }
    }
}

/// Encodes as `{}`, for methods without arguments and results that are ignored.
public struct NoArguments: Codable, Sendable, Equatable {
    public init() {}
}

struct RPCRequest<Arguments: Encodable>: Encodable {
    let method: String
    let arguments: Arguments
    let tag: Int
}

private struct RPCStatus: Decodable {
    let result: String
}

private struct RPCResponse<Arguments: Decodable>: Decodable {
    let arguments: Arguments?
}

extension DecodingError {
    var shortDescription: String {
        func path(_ context: Context) -> String {
            context.codingPath.map { $0.intValue.map(String.init) ?? $0.stringValue }.joined(separator: ".")
        }
        switch self {
        case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context):
            return "\(path(context)): \(context.debugDescription)"
        case .keyNotFound(let key, let context):
            return "missing key \(key.stringValue) at \(path(context))"
        @unknown default:
            return "\(self)"
        }
    }
}
