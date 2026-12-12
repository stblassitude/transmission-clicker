import Foundation
import Testing
import TransmissionKit

@MainActor
@Suite("TorrentStore")
struct StoreTests {
    @Test func refreshLoadsEverything() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        let store = TorrentStore(client: env.client)
        try await store.refresh()
        #expect(store.state == .connected)
        #expect(store.torrents.count == 30)
        #expect(store.torrents.map(\.queuePosition) == Array(0..<30))
        #expect(store.session?.rpcVersion == 17)
        #expect(store.stats?.torrentCount == 30)
        #expect(store.freeSpace?.sizeBytes ?? 0 > 0)
    }

    @Test func incrementalRefreshAppliesRemovals() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        let store = TorrentStore(client: env.client)
        try await store.refresh()
        // Remove behind the store's back; the next (incremental) refresh must notice.
        try await env.client.remove(ids: .ids([3, 4]), deleteLocalData: true)
        try await store.refresh()
        #expect(store.torrents.count == 28)
        #expect(store.torrent(id: 3) == nil)
    }

    @Test func actionsUpdateImmediately() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        let store = TorrentStore(client: env.client)
        try await store.refresh()
        await store.perform(.stop, on: [1, 2])
        #expect(store.torrent(id: 1)?.status == .stopped)
        #expect(store.torrent(id: 2)?.status == .stopped)
        await store.remove([1], deleteData: false)
        #expect(store.torrent(id: 1) == nil)
        #expect(store.actionError == nil)
    }

    @Test func alternateSpeedToggle() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        let store = TorrentStore(client: env.client)
        try await store.refresh()
        await store.setAlternateSpeedEnabled(true)
        #expect(store.session?.altSpeedEnabled == true)
        #expect(try await env.client.sessionGet().altSpeedEnabled)
    }

    @Test func failedConnectionIsReported() async throws {
        let client = TransmissionClient(configuration: ServerConfiguration(host: "127.0.0.1", port: 1, timeout: 2))
        let store = TorrentStore(client: client)
        await #expect(throws: TransmissionError.self) {
            try await store.refresh()
        }
    }
}
