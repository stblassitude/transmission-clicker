import Foundation
import TransmissionKit
import TransmissionMock

/// A mock daemon on a free local port plus a client connected to it.
struct MockEnvironment {
    let server: MockHTTPServer
    let client: TransmissionClient
    var daemon: MockDaemon { server.daemon }

    static func start(
        serverUser: String? = nil,
        serverPassword: String? = nil,
        clientUser: String? = nil,
        clientPassword: String? = nil,
        sampleData: Bool = true
    ) async throws -> MockEnvironment {
        var configuration = MockHTTPServer.Configuration()
        configuration.port = 0
        configuration.username = serverUser
        configuration.password = serverPassword
        let server = MockHTTPServer(daemon: MockDaemon(sampleData: sampleData), configuration: configuration)
        let port = try await server.start()
        let client = TransmissionClient(configuration: ServerConfiguration(
            host: "127.0.0.1", port: Int(port), username: clientUser, password: clientPassword, timeout: 5
        ))
        return MockEnvironment(server: server, client: client)
    }
}
