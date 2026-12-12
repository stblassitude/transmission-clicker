import Foundation
import Testing
@testable import TransmissionKit

@Suite("Models and filters")
struct ModelTests {
    func torrent(_ json: String) throws -> Torrent {
        try JSONDecoder().decode(Torrent.self, from: Data(json.utf8))
    }

    @Test func missingFieldsGetDefaults() throws {
        let t = try torrent(#"{"id": 7, "name": "x"}"#)
        #expect(t.id == 7)
        #expect(t.status == .stopped)
        #expect(t.uploadRatio == -1)
        #expect(t.eta == -1)
        #expect(t.addedDate == nil)
        #expect(t.labels.isEmpty)
        #expect(!t.isFetchingMetadata)
    }

    @Test func unknownStatusAndErrorValuesAreTolerated() throws {
        let t = try torrent(#"{"id": 1, "status": 42, "error": 9}"#)
        #expect(t.status == .stopped)
        #expect(t.error == .localError)
    }

    @Test func sortKeys() throws {
        let unknown = try torrent(#"{"id": 1, "eta": -2, "uploadRatio": -2}"#)
        let known = try torrent(#"{"id": 2, "eta": 60, "uploadRatio": 0.5}"#)
        #expect(unknown.etaSortKey > known.etaSortKey)
        #expect(unknown.ratioSortKey > known.ratioSortKey)
    }

    @Test func rpcEnvelopeFailureWinsOverArguments() throws {
        let data = Data(#"{"result": "duplicate torrent", "arguments": {}}"#.utf8)
        #expect(throws: TransmissionError.rpcFailure("duplicate torrent")) {
            try TransmissionClient.decode(data, as: TorrentGetResponse.self)
        }
    }

    @Test func idsEncoding() throws {
        let encoded = try JSONEncoder().encode([TorrentIDs.ids([1, 2]), .hashes(["ab"]), .recentlyActive])
        #expect(String(decoding: encoded, as: UTF8.self) == #"[[1,2],["ab"],"recently-active"]"#)
    }

    @Test func serverURL() {
        #expect(ServerConfiguration(host: "nas.local").url?.absoluteString == "http://nas.local:9091/transmission/rpc")
        #expect(ServerConfiguration(host: "::1", port: 443, useTLS: true, rpcPath: "rpc").url?.absoluteString == "https://[::1]:443/rpc")
        #expect(ServerConfiguration(host: "nas", port: 0).url == nil)
    }

    @Test func filterCountsAgainstSampleData() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        let torrents = try await env.client.torrentGet().torrents
        let counts = FilterCounts(torrents: torrents)
        #expect(counts.status[.all] == 30)
        #expect(counts.status[.error] == 1)
        #expect(counts.status[.stopped] == torrents.filter { $0.status == .stopped }.count)
        #expect(counts.folders.map(\.path).contains("/data/media/movies"))
        #expect(counts.labels.first { $0.name == "linux" }?.count == 10)
        #expect(counts.trackers.contains { $0.host == "films.tracker.example" })

        let movies = torrents.filtered(by: .folder("/data/media/movies"), search: "")
        #expect(movies.allSatisfy { $0.downloadDir == "/data/media/movies" })
        let search = torrents.filtered(by: .status(.all), search: "UBUNTU")
        #expect(search.map(\.id) == [1])
    }
}
