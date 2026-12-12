import Foundation

/// Errors raised by ``TransmissionClient``.
public enum TransmissionError: Error, Sendable, Equatable, LocalizedError {
    /// The configured host, port and path do not form a valid URL.
    case invalidURL
    /// The daemon rejected the credentials (HTTP 401).
    case unauthorized
    /// The daemon refused the client, usually because of its RPC whitelist (HTTP 403).
    case forbidden
    /// The daemon kept answering 409 without a usable session id.
    case sessionHandshakeFailed
    /// Any other unexpected HTTP status.
    case httpStatus(Int)
    /// The daemon answered, but `result` was not `"success"`.
    case rpcFailure(String)
    /// The response could not be decoded.
    case invalidResponse(String)
    /// Network-level failure (DNS, connection refused, timeout, TLS, …).
    case transport(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            "The server address is invalid."
        case .unauthorized:
            "The user name or password was rejected by the server."
        case .forbidden:
            "The server refused the connection. Check the RPC whitelist of the Transmission daemon."
        case .sessionHandshakeFailed:
            "The server did not provide a valid session id."
        case .httpStatus(let code):
            "The server answered with HTTP status \(code)."
        case .rpcFailure(let message):
            "The server reported an error: \(message)"
        case .invalidResponse(let detail):
            "The server sent an unexpected response (\(detail))."
        case .transport(let message):
            message
        }
    }
}
