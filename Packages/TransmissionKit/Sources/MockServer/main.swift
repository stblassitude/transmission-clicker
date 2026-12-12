import Foundation
import TransmissionMock

let usage = """
    Usage: swift run MockServer [options]

    Simulated Transmission daemon for testing Transmission Clicker.

    Options:
      --host <address>          Address to listen on (default 127.0.0.1; use 0.0.0.0 for devices)
      --port <port>             Port to listen on (default 9091)
      --rpc-path <path>         RPC endpoint path (default /transmission/rpc)
      --user <name>             Require Basic authentication with this user name
      --password <password>     Password for --user (default empty)
      --latency <ms>            Delay every response by this many milliseconds
      --fail-rate <0-1>         Answer this fraction of RPC requests with HTTP 500
      --rotate-session <sec>    Change the session id every <sec> seconds (exercises HTTP 409)
      --empty                   Start without sample torrents
      --quiet                   Do not log requests
      --help                    Show this help
    """

setvbuf(stdout, nil, _IOLBF, 0)

var configuration = MockHTTPServer.Configuration()
configuration.logRequests = true
var sampleData = true
var sessionLifetime: TimeInterval?

var arguments = CommandLine.arguments.dropFirst()
@MainActor func value(for option: String) -> String {
    guard let value = arguments.popFirst() else {
        FileHandle.standardError.write(Data("Missing value for \(option)\n".utf8))
        exit(2)
    }
    return value
}

while let argument = arguments.popFirst() {
    switch argument {
    case "--host": configuration.host = value(for: argument)
    case "--port": configuration.port = UInt16(value(for: argument)) ?? 9091
    case "--rpc-path": configuration.rpcPath = value(for: argument)
    case "--user": configuration.username = value(for: argument)
    case "--password": configuration.password = value(for: argument)
    case "--latency": configuration.latency = .milliseconds(Int(value(for: argument)) ?? 0)
    case "--fail-rate": configuration.failureRate = Double(value(for: argument)) ?? 0
    case "--rotate-session": sessionLifetime = TimeInterval(value(for: argument))
    case "--empty": sampleData = false
    case "--quiet": configuration.logRequests = false
    case "--help", "-h":
        print(usage)
        exit(0)
    default:
        FileHandle.standardError.write(Data("Unknown option \(argument)\n\n\(usage)\n".utf8))
        exit(2)
    }
}

let daemon = MockDaemon(sampleData: sampleData)
daemon.sessionIDLifetime = sessionLifetime
let server = MockHTTPServer(daemon: daemon, configuration: configuration)

do {
    let port = try await server.start()
    let auth = configuration.username.map { " (user \"\($0)\")" } ?? ""
    print("Mock Transmission daemon with \(daemon.torrentCount) torrents listening on http://\(configuration.host):\(port)\(configuration.rpcPath)\(auth)")
    print("Press Ctrl-C to stop.")
    while true {
        try await Task.sleep(for: .seconds(3600))
    }
} catch {
    FileHandle.standardError.write(Data("Could not start server: \(error)\n".utf8))
    exit(1)
}
