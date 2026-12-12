import Foundation
import Testing
import TransmissionKit
import TransmissionMock

@Suite("TransmissionClient against the mock daemon")
struct ClientTests {
    @Test func sessionHandshakeAndSessionGet() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        let session = try await env.client.sessionGet()
        #expect(session.version == "4.0.6 (mock)")
        #expect(session.rpcVersion == MockDaemon.rpcVersion)
        #expect(session.downloadDir == "/data/downloads")
        #expect(session.altSpeedEnabled == false)
    }

    @Test func rotatedSessionIDIsRenegotiated() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        _ = try await env.client.sessionStats()
        env.daemon.sessionIDLifetime = 0.1
        try await Task.sleep(for: .milliseconds(200))
        let stats = try await env.client.sessionStats()
        #expect(stats.torrentCount == 30)
    }

    @Test func wrongCredentialsAreRejected() async throws {
        let env = try await MockEnvironment.start(serverUser: "admin", serverPassword: "secret", clientUser: "admin", clientPassword: "wrong")
        defer { env.server.stop() }
        await #expect(throws: TransmissionError.unauthorized) {
            try await env.client.sessionGet()
        }
    }

    @Test func correctCredentialsAreAccepted() async throws {
        let env = try await MockEnvironment.start(serverUser: "admin", serverPassword: "secret", clientUser: "admin", clientPassword: "secret")
        defer { env.server.stop() }
        let stats = try await env.client.sessionStats()
        #expect(stats.torrentCount == 30)
    }

    @Test func unreachableServerIsATransportError() async throws {
        let client = TransmissionClient(configuration: ServerConfiguration(host: "127.0.0.1", port: 1, timeout: 2))
        await #expect {
            try await client.sessionGet()
        } throws: { error in
            if case .transport = error as? TransmissionError { return true }
            return false
        }
    }

    @Test func invalidHostIsRejected() async throws {
        let client = TransmissionClient(configuration: ServerConfiguration(host: " "))
        await #expect(throws: TransmissionError.invalidURL) {
            try await client.sessionGet()
        }
    }

    @Test func rpcFailureIsReported() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        await #expect(throws: TransmissionError.rpcFailure("directory path is not absolute")) {
            try await env.client.freeSpace(path: "relative/path")
        }
    }

    @Test func torrentGetDecodesAllListFields() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        let response = try await env.client.torrentGet()
        #expect(response.torrents.count == 30)
        let ubuntu = try #require(response.torrents.first { $0.id == 1 })
        #expect(ubuntu.name == "ubuntu-26.04-desktop-amd64.iso")
        #expect(ubuntu.status == .seed)
        #expect(ubuntu.percentDone == 1)
        #expect(ubuntu.trackerHosts == ["tracker.distro.example", "open.tracker.example"])
        #expect(ubuntu.labels == ["linux"])
        #expect(ubuntu.addedDate != nil)
        #expect(ubuntu.hashString.count == 40)
        #expect(ubuntu.magnetLink.hasPrefix("magnet:?xt=urn:btih:"))
        let broken = try #require(response.torrents.first { $0.name.hasPrefix("Broken Tracker") })
        #expect(broken.error == .trackerError)
        #expect(!broken.errorString.isEmpty)
    }

    @Test func recentlyActiveReportsRemovedTorrents() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        try await env.client.remove(ids: .single(2), deleteLocalData: false)
        let response = try await env.client.torrentGet(fields: ["id"], ids: .recentlyActive)
        #expect(response.removed == [2])
        let all = try await env.client.torrentGet(fields: ["id"])
        #expect(all.torrents.count == 29)
    }

    @Test func stopAndStartNow() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        try await env.client.perform(.stop, ids: .single(1))
        var torrent = try #require(try await env.client.torrentGet(fields: ["id", "status"], ids: .single(1)).torrents.first)
        #expect(torrent.status == .stopped)
        try await env.client.perform(.startNow, ids: .single(1))
        torrent = try #require(try await env.client.torrentGet(fields: ["id", "status"], ids: .single(1)).torrents.first)
        #expect(torrent.status == .seed)
    }

    @Test func stopAllWithoutIDs() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        try await env.client.perform(.stop, ids: nil)
        let torrents = try await env.client.torrentGet(fields: ["id", "status"]).torrents
        #expect(torrents.allSatisfy { $0.status == .stopped })
    }

    @Test func moveToTopOfQueue() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        try await env.client.moveInQueue(.top, ids: .single(5))
        let torrents = try await env.client.torrentGet(fields: ["id", "queuePosition"]).torrents
        #expect(torrents.first { $0.id == 5 }?.queuePosition == 0)
        #expect(torrents.first { $0.id == 1 }?.queuePosition == 1)
        #expect(Set(torrents.map(\.queuePosition)) == Set(0..<30))
    }

    @Test func addMagnetAndDetectDuplicate() async throws {
        let env = try await MockEnvironment.start(sampleData: false)
        defer { env.server.stop() }
        let magnet = "magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567&dn=Test%20Magnet"
        let added = try await env.client.add(TorrentAddRequest(source: .link(magnet), downloadDir: "/data/test", paused: true))
        #expect(!added.isDuplicate)
        #expect(added.torrent.name == "Test Magnet")
        let again = try await env.client.add(TorrentAddRequest(source: .link(magnet)))
        #expect(again.isDuplicate)
        #expect(again.torrent.id == added.torrent.id)
        let torrent = try #require(try await env.client.torrentGet(ids: .single(added.torrent.id)).torrents.first)
        #expect(torrent.status == .stopped)
        #expect(torrent.downloadDir == "/data/test")
        #expect(torrent.isFetchingMetadata)
    }

    @Test func altSpeedToggle() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        var update = SessionUpdate()
        update.altSpeedEnabled = true
        try await env.client.sessionSet(update)
        #expect(try await env.client.sessionGet().altSpeedEnabled)
    }

    @Test func renameAndSetLocation() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        let result = try await env.client.renamePath(id: 1, path: "ubuntu-26.04-desktop-amd64.iso", name: "ubuntu.iso")
        #expect(result.name == "ubuntu.iso")
        try await env.client.setLocation(ids: .single(1), location: "/data/moved", move: true)
        let torrent = try #require(try await env.client.torrentGet(fields: ["id", "name", "downloadDir"], ids: .single(1)).torrents.first)
        #expect(torrent.name == "ubuntu.iso")
        #expect(torrent.downloadDir == "/data/moved")
    }
}
