import Foundation

/// Everything needed to reach one Transmission daemon.
public struct ServerConfiguration: Sendable, Hashable {
    public var host: String
    public var port: Int
    public var useTLS: Bool
    public var rpcPath: String
    public var username: String?
    public var password: String?
    public var timeout: TimeInterval

    public static let defaultPort = 9091
    public static let defaultRPCPath = "/transmission/rpc"

    public init(
        host: String,
        port: Int = ServerConfiguration.defaultPort,
        useTLS: Bool = false,
        rpcPath: String = ServerConfiguration.defaultRPCPath,
        username: String? = nil,
        password: String? = nil,
        timeout: TimeInterval = 30
    ) {
        self.host = host
        self.port = port
        self.useTLS = useTLS
        self.rpcPath = rpcPath
        self.username = username
        self.password = password
        self.timeout = timeout
    }

    /// The RPC endpoint URL, or `nil` if host/port/path are invalid.
    public var url: URL? {
        let trimmedHost = host.trimmingCharacters(in: .whitespaces)
        guard !trimmedHost.isEmpty, (1...65535).contains(port) else { return nil }
        var components = URLComponents()
        components.scheme = useTLS ? "https" : "http"
        // Bare IPv6 literals need brackets in a URL.
        if trimmedHost.contains(":"), !trimmedHost.hasPrefix("[") {
            components.percentEncodedHost = "[\(trimmedHost)]"
        } else {
            components.host = trimmedHost
        }
        components.port = port
        let path = rpcPath.trimmingCharacters(in: .whitespaces)
        components.path = path.hasPrefix("/") ? path : "/" + path
        return components.url
    }

    /// Value for the `Authorization` header, if credentials are configured.
    var basicAuthorization: String? {
        guard let username, !username.isEmpty else { return nil }
        let token = Data("\(username):\(password ?? "")".utf8).base64EncodedString()
        return "Basic \(token)"
    }
}
