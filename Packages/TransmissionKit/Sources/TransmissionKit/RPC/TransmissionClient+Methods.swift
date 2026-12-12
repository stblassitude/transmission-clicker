import Foundation

/// Selects torrents in RPC calls. Omitting `ids` (passing `nil`) means "all torrents".
public enum TorrentIDs: Sendable, Hashable, Encodable {
    case ids([Int])
    case hashes([String])
    /// Torrents that changed recently; `torrent-get` then also reports removed ids.
    case recentlyActive

    public static func single(_ id: Int) -> TorrentIDs { .ids([id]) }

    public static func set(_ ids: some Sequence<Int>) -> TorrentIDs { .ids(ids.sorted()) }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .ids(let ids): try container.encode(ids)
        case .hashes(let hashes): try container.encode(hashes)
        case .recentlyActive: try container.encode("recently-active")
        }
    }
}

/// Simple per-torrent commands that only take `ids`.
public enum TorrentAction: String, Sendable, CaseIterable {
    case start = "torrent-start"
    case startNow = "torrent-start-now"
    case stop = "torrent-stop"
    case verify = "torrent-verify"
    case reannounce = "torrent-reannounce"
}

public enum QueueMove: String, Sendable, CaseIterable {
    case top = "queue-move-top"
    case up = "queue-move-up"
    case down = "queue-move-down"
    case bottom = "queue-move-bottom"
}

public struct TorrentGetResponse: Sendable, Decodable {
    public var torrents: [Torrent]
    /// Ids removed since the last `recently-active` query.
    public var removed: [Int]

    enum CodingKeys: String, CodingKey { case torrents, removed }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        torrents = try c.decode(.torrents, default: [])
        removed = try c.decode(.removed, default: [])
    }
}

/// Options for `torrent-add`.
public struct TorrentAddRequest: Encodable, Sendable {
    public enum Source: Sendable {
        /// A magnet link or the URL of a .torrent file, fetched by the daemon.
        case link(String)
        /// The contents of a .torrent file.
        case metainfo(Data)
    }

    public var source: Source
    public var downloadDir: String?
    public var paused: Bool?
    public var peerLimit: Int?
    public var bandwidthPriority: Int?
    public var filesWanted: [Int]?
    public var filesUnwanted: [Int]?
    public var priorityHigh: [Int]?
    public var priorityLow: [Int]?
    public var priorityNormal: [Int]?
    public var labels: [String]?

    public init(source: Source, downloadDir: String? = nil, paused: Bool? = nil) {
        self.source = source
        self.downloadDir = downloadDir
        self.paused = paused
    }

    enum CodingKeys: String, CodingKey {
        case filename, metainfo, paused, bandwidthPriority, labels
        case downloadDir = "download-dir"
        case peerLimit = "peer-limit"
        case filesWanted = "files-wanted"
        case filesUnwanted = "files-unwanted"
        case priorityHigh = "priority-high"
        case priorityLow = "priority-low"
        case priorityNormal = "priority-normal"
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch source {
        case .link(let link): try c.encode(link, forKey: .filename)
        case .metainfo(let data): try c.encode(data.base64EncodedString(), forKey: .metainfo)
        }
        try c.encodeIfPresent(downloadDir, forKey: .downloadDir)
        try c.encodeIfPresent(paused, forKey: .paused)
        try c.encodeIfPresent(peerLimit, forKey: .peerLimit)
        try c.encodeIfPresent(bandwidthPriority, forKey: .bandwidthPriority)
        try c.encodeIfPresent(filesWanted, forKey: .filesWanted)
        try c.encodeIfPresent(filesUnwanted, forKey: .filesUnwanted)
        try c.encodeIfPresent(priorityHigh, forKey: .priorityHigh)
        try c.encodeIfPresent(priorityLow, forKey: .priorityLow)
        try c.encodeIfPresent(priorityNormal, forKey: .priorityNormal)
        try c.encodeIfPresent(labels, forKey: .labels)
    }
}

public struct TorrentAddResult: Sendable, Decodable {
    public struct Added: Sendable, Hashable, Decodable {
        public var id: Int
        public var name: String
        public var hashString: String
    }

    public var torrent: Added
    /// `true` if the daemon already had this torrent.
    public var isDuplicate: Bool

    enum CodingKeys: String, CodingKey {
        case added = "torrent-added"
        case duplicate = "torrent-duplicate"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let added = try c.decodeIfPresent(Added.self, forKey: .added) {
            torrent = added
            isDuplicate = false
        } else {
            torrent = try c.decode(Added.self, forKey: .duplicate)
            isDuplicate = true
        }
    }
}

public struct RenameResult: Sendable, Decodable {
    public var id: Int
    public var path: String
    public var name: String
}

// MARK: - Typed calls

private struct IDsArguments: Encodable, Sendable {
    var ids: TorrentIDs?
}

private struct TorrentGetArguments: Encodable, Sendable {
    var fields: [String]
    var ids: TorrentIDs?
}

private struct RemoveArguments: Encodable, Sendable {
    var ids: TorrentIDs
    var deleteLocalData: Bool

    enum CodingKeys: String, CodingKey {
        case ids
        case deleteLocalData = "delete-local-data"
    }
}

private struct SetLocationArguments: Encodable, Sendable {
    var ids: TorrentIDs
    var location: String
    var move: Bool
}

private struct RenameArguments: Encodable, Sendable {
    var ids: TorrentIDs
    var path: String
    var name: String
}

private struct PathArguments: Encodable, Sendable {
    var path: String
}

private struct TorrentSetArguments: Encodable, Sendable {
    var ids: TorrentIDs
    var update: TorrentSettingsUpdate

    func encode(to encoder: any Encoder) throws {
        // `ids` and the update's keys share one flat object.
        try update.encode(to: encoder)
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ids, forKey: .ids)
    }

    enum CodingKeys: String, CodingKey { case ids }
}

private struct SessionGetArguments: Encodable, Sendable {
    var fields: [String]?
}

private struct DetailsResponse: Decodable, Sendable {
    var torrents: [TorrentDetails]
}

private struct PortTestResult: Decodable, Sendable {
    var portIsOpen: Bool

    enum CodingKeys: String, CodingKey { case portIsOpen = "port-is-open" }
}

private struct BlocklistUpdateResult: Decodable, Sendable {
    var blocklistSize: Int

    enum CodingKeys: String, CodingKey { case blocklistSize = "blocklist-size" }
}

extension TransmissionClient {
    public func sessionGet() async throws -> Session {
        try await call("session-get", arguments: SessionGetArguments(fields: nil))
    }

    public func sessionSet(_ update: SessionUpdate) async throws {
        _ = try await call("session-set", arguments: update, as: NoArguments.self)
    }

    public func sessionStats() async throws -> SessionStats {
        try await call("session-stats")
    }

    public func torrentGet(fields: [String] = Torrent.listFields, ids: TorrentIDs? = nil) async throws -> TorrentGetResponse {
        try await call("torrent-get", arguments: TorrentGetArguments(fields: fields, ids: ids))
    }

    /// Runs a simple command. `ids == nil` applies it to all torrents.
    public func perform(_ action: TorrentAction, ids: TorrentIDs?) async throws {
        _ = try await call(action.rawValue, arguments: IDsArguments(ids: ids), as: NoArguments.self)
    }

    public func moveInQueue(_ move: QueueMove, ids: TorrentIDs) async throws {
        _ = try await call(move.rawValue, arguments: IDsArguments(ids: ids), as: NoArguments.self)
    }

    /// Removes torrents. Unlike other calls, `ids` is required so a missing selection can never
    /// remove every torrent on the server.
    public func remove(ids: TorrentIDs, deleteLocalData: Bool) async throws {
        _ = try await call(
            "torrent-remove",
            arguments: RemoveArguments(ids: ids, deleteLocalData: deleteLocalData),
            as: NoArguments.self
        )
    }

    public func add(_ request: TorrentAddRequest) async throws -> TorrentAddResult {
        try await call("torrent-add", arguments: request)
    }

    public func setLocation(ids: TorrentIDs, location: String, move: Bool) async throws {
        _ = try await call(
            "torrent-set-location",
            arguments: SetLocationArguments(ids: ids, location: location, move: move),
            as: NoArguments.self
        )
    }

    public func renamePath(id: Int, path: String, name: String) async throws -> RenameResult {
        try await call("torrent-rename-path", arguments: RenameArguments(ids: .single(id), path: path, name: name))
    }

    /// Detail fields of one torrent (files, trackers, peers, pieces, per-torrent settings).
    public func torrentDetails(id: Int) async throws -> TorrentDetails? {
        let response = try await call(
            "torrent-get",
            arguments: TorrentGetArguments(fields: TorrentDetails.fields, ids: .single(id)),
            as: DetailsResponse.self
        )
        return response.torrents.first
    }

    public func torrentSet(ids: TorrentIDs, _ update: TorrentSettingsUpdate) async throws {
        _ = try await call("torrent-set", arguments: TorrentSetArguments(ids: ids, update: update), as: NoArguments.self)
    }

    public func freeSpace(path: String) async throws -> FreeSpace {
        try await call("free-space", arguments: PathArguments(path: path))
    }

    public func portTest() async throws -> Bool {
        try await call("port-test", as: PortTestResult.self).portIsOpen
    }

    public func blocklistUpdate() async throws -> Int {
        try await call("blocklist-update", as: BlocklistUpdateResult.self).blocklistSize
    }
}
