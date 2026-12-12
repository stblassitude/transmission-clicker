import CryptoKit
import Foundation
import Testing
@testable import TransmissionKit

/// Minimal bencode encoder for test fixtures.
indirect enum B {
    case i(Int)
    case s(String)
    case l([B])
    case d([(String, B)])

    var encoded: String {
        switch self {
        case .i(let n): "i\(n)e"
        case .s(let str): "\(str.utf8.count):\(str)"
        case .l(let items): "l" + items.map(\.encoded).joined() + "e"
        case .d(let pairs): "d" + pairs.sorted { $0.0 < $1.0 }.map { B.s($0.0).encoded + $0.1.encoded }.joined() + "e"
        }
    }
}

/// A small multi-file torrent.
enum SampleTorrent {
    static let info = B.d([
        ("files", .l([
            .d([("length", .i(1000)), ("path", .l([.s("a.txt")]))]),
            .d([("length", .i(2000)), ("path", .l([.s("sub"), .s("b.bin")]))]),
            .d([("length", .i(300)), ("path", .l([.s("sub"), .s("c.nfo")]))]),
        ])),
        ("name", .s("Sample")),
        ("piece length", .i(16384)),
        ("private", .i(1)),
    ]).encoded
    static let data = Data(B.d([
        ("announce", .s("http://tracker.example/announce")),
        ("comment", .s("test")),
        ("created by", .s("unit")),
        ("creation date", .i(1_700_000_000)),
        ("info", .d([])),
    ]).encoded.replacingOccurrences(of: "4:infode", with: "4:info" + info).utf8)
}

@Suite("Phase 2: metainfo, details, editing")
struct Phase2Tests {
    @Test func parsesMetainfo() throws {
        let meta = try TorrentMetainfo(data: SampleTorrent.data)
        #expect(meta.name == "Sample")
        #expect(meta.files.map(\.name) == ["Sample/a.txt", "Sample/sub/b.bin", "Sample/sub/c.nfo"])
        #expect(meta.totalSize == 3300)
        #expect(meta.isPrivate)
        #expect(meta.pieceLength == 16384)
        #expect(meta.comment == "test")
        #expect(meta.trackers == ["http://tracker.example/announce"])
        let expected = Insecure.SHA1.hash(data: Data(SampleTorrent.info.utf8)).map { String(format: "%02x", $0) }.joined()
        #expect(meta.infoHash == expected)
        #expect(meta.magnetLink.hasPrefix("magnet:?xt=urn:btih:\(expected)"))
    }

    @Test func rejectsGarbage() {
        #expect(throws: TorrentMetainfo.ParseError.self) { try TorrentMetainfo(data: Data("not a torrent".utf8)) }
        #expect(throws: TorrentMetainfo.ParseError.missingInfo) { try TorrentMetainfo(data: Data("d3:fooi1ee".utf8)) }
    }

    @Test func buildsFileTree() throws {
        let meta = try TorrentMetainfo(data: SampleTorrent.data)
        let tree = FileTreeNode.tree(of: meta.files)
        #expect(tree.count == 1)
        let root = try #require(tree.first)
        #expect(root.name == "Sample")
        #expect(root.length == 3300)
        #expect(root.children?.map(\.name) == ["sub", "a.txt"])
        #expect(root.children?.first?.fileIndices.sorted() == [1, 2])
        #expect(FileTreeNode.displayTree(of: meta.files).map(\.name) == ["sub", "a.txt"])
    }

    @Test func sessionDiff() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        let old = try await env.client.sessionGet()
        var new = old
        #expect(SessionUpdate(from: old, to: new).isEmpty)
        new.peerPort = 50000
        new.altSpeedTimeDay = 62
        let update = SessionUpdate(from: old, to: new)
        #expect(update.peerPort == 50000)
        #expect(update.altSpeedTimeDay == 62)
        #expect(update.downloadDir == nil)
        try await env.client.sessionSet(update)
        let reloaded = try await env.client.sessionGet()
        #expect(reloaded.peerPort == 50000)
        #expect(reloaded.altSpeedTimeDay == 62)
    }

    @Test func detailsDecodeFromMock() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        let details = try #require(try await env.client.torrentDetails(id: 6))
        #expect(details.files.count == 3)
        #expect(details.files[0].name.hasPrefix("Linux Mint 23 Cinnamon/"))
        #expect(details.trackerStats.count == 2)
        #expect(details.pieceCount > 0)
        #expect((0..<details.pieceCount).allSatisfy(details.hasPiece))
        #expect(details.trackerList.components(separatedBy: "\n\n").count == 2)
    }

    @MainActor
    @Test func editFilesTrackersAndSettings() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        let store = TorrentStore(client: env.client)
        try await store.refresh()
        let model = TorrentDetailModel(torrentID: 6, store: store)
        await model.refresh()

        await model.setWanted(false, files: [1, 2])
        await model.setPriority(.high, files: [0])
        #expect(model.details?.files.map(\.wanted) == [true, false, false])
        #expect(model.details?.files[0].priority == .high)

        await model.addTrackers(["udp://new.tracker.example:80/announce"])
        #expect(model.details?.trackers.count == 3)
        let firstID = try #require(model.details?.trackers.first?.id)
        await model.removeTrackers(ids: [firstID])
        #expect(model.details?.trackers.count == 2)
        #expect(model.details?.trackers.contains { $0.announce == "udp://new.tracker.example:80/announce" } == true)

        var settings = TorrentSettingsUpdate()
        settings.downloadLimited = true
        settings.downloadLimit = 250
        settings.seedRatioMode = .single
        settings.seedRatioLimit = 1.5
        settings.bandwidthPriority = .high
        settings.labels = ["a", "b"]
        await model.apply(settings)
        let details = try #require(model.details)
        #expect(details.downloadLimited && details.downloadLimit == 250)
        #expect(details.seedRatioMode == .single && details.seedRatioLimit == 1.5)
        #expect(details.bandwidthPriority == .high)
        #expect(details.labels == ["a", "b"])
        #expect(model.actionError == nil)
    }

    @MainActor
    @Test func addMetainfoWithUnwantedFiles() async throws {
        let env = try await MockEnvironment.start(sampleData: false)
        defer { env.server.stop() }
        let store = TorrentStore(client: env.client)
        var request = TorrentAddRequest(source: .metainfo(SampleTorrent.data), downloadDir: "/data/x", paused: true)
        request.filesUnwanted = [2]
        request.priorityHigh = [0]
        let result = try await store.add(request)
        #expect(result.torrent.name == "Sample")
        let details = try #require(try await env.client.torrentDetails(id: result.torrent.id))
        #expect(details.files.map(\.wanted) == [true, true, false])
        #expect(details.files[0].priority == .high)
    }

    @MainActor
    @Test func renameAndMoveThroughStore() async throws {
        let env = try await MockEnvironment.start()
        defer { env.server.stop() }
        let store = TorrentStore(client: env.client)
        try await store.refresh()
        try await store.rename(6, to: "Mint")
        #expect(store.torrent(id: 6)?.name == "Mint")
        try await store.setLocation([6, 7], location: "/data/new", moveData: true)
        #expect(store.torrent(id: 7)?.downloadDir == "/data/new")
        #expect(store.knownFolders.contains("/data/new"))
    }

    @Test func trackerReplaceEncoding() throws {
        var update = TorrentSettingsUpdate()
        update.trackerReplace = [(3, "http://a/announce")]
        let json = String(decoding: try JSONEncoder().encode(update), as: UTF8.self)
        #expect(json == #"{"trackerReplace":[3,"http:\/\/a\/announce"]}"#)
    }
}
