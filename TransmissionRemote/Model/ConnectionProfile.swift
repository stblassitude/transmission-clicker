import Foundation
import TransmissionKit

/// A saved connection to a Transmission daemon. The password is kept in the Keychain.
nonisolated struct ConnectionProfile: Identifiable, Hashable, Codable, Sendable {
    var id = UUID()
    var name = ""
    var host = ""
    var port = ServerConfiguration.defaultPort
    var useTLS = false
    var rpcPath = ServerConfiguration.defaultRPCPath
    var requiresAuthentication = false
    var username = ""

    /// Name shown in lists; falls back to the host name.
    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? host : trimmed
    }

    var isValid: Bool {
        serverConfiguration(password: nil).url != nil
    }

    /// Short description such as `nas.local:9091`.
    var address: String {
        "\(useTLS ? "https://" : "")\(host):\(port)"
    }

    func serverConfiguration(password: String?) -> ServerConfiguration {
        ServerConfiguration(
            host: host,
            port: port,
            useTLS: useTLS,
            rpcPath: rpcPath,
            username: requiresAuthentication ? username : nil,
            password: requiresAuthentication ? password : nil
        )
    }
}
