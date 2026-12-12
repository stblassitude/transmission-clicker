import Foundation

/// Priority of a file or torrent (`priorities`, `bandwidthPriority`).
public enum Priority: Int, Sendable, Hashable, CaseIterable, Codable {
    case low = -1
    case normal = 0
    case high = 1
}

/// How a per-torrent limit relates to the session-wide one (`seedRatioMode`, `seedIdleMode`).
public enum LimitMode: Int, Sendable, Hashable, CaseIterable, Codable {
    /// Use the session-wide setting.
    case global = 0
    /// Use this torrent's own limit.
    case single = 1
    /// No limit.
    case unlimited = 2
}

/// One file of a torrent, combining `files` and `fileStats`.
public struct TorrentFile: Identifiable, Hashable, Sendable {
    /// Index of the file in the torrent, as used by `files-wanted` and friends.
    public var index: Int
    /// Path relative to the download directory, including the torrent's top folder.
    public var name: String
    public var length: Int64
    public var bytesCompleted: Int64
    public var wanted: Bool
    public var priority: Priority

    public var id: Int { index }
    public var progress: Double { length > 0 ? Double(bytesCompleted) / Double(length) : 1 }

    public init(index: Int, name: String, length: Int64, bytesCompleted: Int64 = 0, wanted: Bool = true, priority: Priority = .normal) {
        self.index = index
        self.name = name
        self.length = length
        self.bytesCompleted = bytesCompleted
        self.wanted = wanted
        self.priority = priority
    }
}

/// Announce/scrape state of one tracker (`trackerStats`).
public struct TrackerStat: Identifiable, Hashable, Sendable, Decodable {
    public var id: Int
    public var tier: Int
    public var announce: String
    public var host: String
    public var isBackup: Bool
    public var hasAnnounced: Bool
    public var lastAnnounceSucceeded: Bool
    public var lastAnnounceResult: String
    public var lastAnnounceTime: Date?
    public var nextAnnounceTime: Date?
    public var lastAnnouncePeerCount: Int
    /// 0 inactive, 1 waiting, 2 queued, 3 active.
    public var announceState: Int
    /// `-1` if unknown.
    public var seederCount: Int
    /// `-1` if unknown.
    public var leecherCount: Int
    /// `-1` if unknown.
    public var downloadCount: Int

    enum CodingKeys: String, CodingKey {
        case id, tier, announce, host, sitename, isBackup, hasAnnounced, lastAnnounceSucceeded, lastAnnounceResult
        case lastAnnounceTime, nextAnnounceTime, lastAnnouncePeerCount, announceState
        case seederCount, leecherCount, downloadCount
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(.id, default: 0)
        tier = try c.decode(.tier, default: 0)
        announce = try c.decode(.announce, default: "")
        let host = try c.decode(.host, default: "")
        self.host = host.isEmpty ? (URLComponents(string: announce)?.host ?? announce) : host
        isBackup = try c.decode(.isBackup, default: false)
        hasAnnounced = try c.decode(.hasAnnounced, default: false)
        lastAnnounceSucceeded = try c.decode(.lastAnnounceSucceeded, default: false)
        lastAnnounceResult = try c.decode(.lastAnnounceResult, default: "")
        lastAnnounceTime = try c.decodeTimestamp(.lastAnnounceTime)
        nextAnnounceTime = try c.decodeTimestamp(.nextAnnounceTime)
        lastAnnouncePeerCount = try c.decode(.lastAnnouncePeerCount, default: 0)
        announceState = try c.decode(.announceState, default: 0)
        seederCount = try c.decode(.seederCount, default: -1)
        leecherCount = try c.decode(.leecherCount, default: -1)
        downloadCount = try c.decode(.downloadCount, default: -1)
    }
}

/// A connected peer (`peers`).
public struct Peer: Identifiable, Hashable, Sendable, Decodable {
    public var address: String
    public var port: Int
    public var clientName: String
    public var progress: Double
    /// Bytes per second we receive from this peer.
    public var rateToClient: Int64
    /// Bytes per second we send to this peer.
    public var rateToPeer: Int64
    /// Transmission's flag string, e.g. `"DEX"` (see the Transmission documentation).
    public var flagStr: String
    public var isEncrypted: Bool
    public var isUTP: Bool
    public var isIncoming: Bool

    public var id: String { "\(address):\(port)" }

    enum CodingKeys: String, CodingKey {
        case address, port, clientName, progress, rateToClient, rateToPeer, flagStr, isEncrypted, isUTP, isIncoming
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        address = try c.decode(.address, default: "")
        port = try c.decode(.port, default: 0)
        clientName = try c.decode(.clientName, default: "")
        progress = try c.decode(.progress, default: 0)
        rateToClient = try c.decode(.rateToClient, default: 0)
        rateToPeer = try c.decode(.rateToPeer, default: 0)
        flagStr = try c.decode(.flagStr, default: "")
        isEncrypted = try c.decode(.isEncrypted, default: false)
        isUTP = try c.decode(.isUTP, default: false)
        isIncoming = try c.decode(.isIncoming, default: false)
    }
}

/// Everything shown in the detail tabs of one torrent, fetched only for the selected torrent.
public struct TorrentDetails: Hashable, Sendable, Decodable {
    public var id: Int
    public var files: [TorrentFile]
    public var trackers: [Torrent.Tracker]
    public var trackerStats: [TrackerStat]
    public var peers: [Peer]
    /// Bitfield of pieces present, most significant bit first.
    public var pieces: Data
    public var pieceCount: Int

    // Per-torrent settings (properties dialog).
    public var downloadLimit: Int
    public var downloadLimited: Bool
    public var uploadLimit: Int
    public var uploadLimited: Bool
    public var honorsSessionLimits: Bool
    public var seedRatioLimit: Double
    public var seedRatioMode: LimitMode
    public var seedIdleLimit: Int
    public var seedIdleMode: LimitMode
    public var peerLimit: Int
    public var bandwidthPriority: Priority
    public var labels: [String]

    public static let fields: [String] = [
        "id", "files", "fileStats", "trackers", "trackerStats", "peers", "pieces", "pieceCount",
        "downloadLimit", "downloadLimited", "uploadLimit", "uploadLimited", "honorsSessionLimits",
        "seedRatioLimit", "seedRatioMode", "seedIdleLimit", "seedIdleMode", "peer-limit",
        "bandwidthPriority", "labels",
    ]

    private struct FileInfo: Decodable {
        var name: String
        var length: Int64
        var bytesCompleted: Int64?
    }

    private struct FileStat: Decodable {
        var bytesCompleted: Int64
        var wanted: Bool
        var priority: Int
    }

    enum CodingKeys: String, CodingKey {
        case id, files, fileStats, trackers, trackerStats, peers, pieces, pieceCount
        case downloadLimit, downloadLimited, uploadLimit, uploadLimited, honorsSessionLimits
        case seedRatioLimit, seedRatioMode, seedIdleLimit, seedIdleMode
        case peerLimit = "peer-limit"
        case bandwidthPriority, labels
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        let infos = try c.decode(.files, default: [FileInfo]())
        let stats = try c.decode(.fileStats, default: [FileStat]())
        files = infos.enumerated().map { index, info in
            let stat = index < stats.count ? stats[index] : nil
            return TorrentFile(
                index: index,
                name: info.name,
                length: info.length,
                bytesCompleted: stat?.bytesCompleted ?? info.bytesCompleted ?? 0,
                wanted: stat?.wanted ?? true,
                priority: Priority(rawValue: stat?.priority ?? 0) ?? .normal
            )
        }
        trackers = try c.decode(.trackers, default: [])
        trackerStats = try c.decode(.trackerStats, default: [])
        peers = try c.decode(.peers, default: [])
        pieces = Data(base64Encoded: try c.decode(.pieces, default: "")) ?? Data()
        pieceCount = try c.decode(.pieceCount, default: 0)
        downloadLimit = try c.decode(.downloadLimit, default: 100)
        downloadLimited = try c.decode(.downloadLimited, default: false)
        uploadLimit = try c.decode(.uploadLimit, default: 100)
        uploadLimited = try c.decode(.uploadLimited, default: false)
        honorsSessionLimits = try c.decode(.honorsSessionLimits, default: true)
        seedRatioLimit = try c.decode(.seedRatioLimit, default: 2)
        seedRatioMode = LimitMode(rawValue: try c.decode(.seedRatioMode, default: 0)) ?? .global
        seedIdleLimit = try c.decode(.seedIdleLimit, default: 30)
        seedIdleMode = LimitMode(rawValue: try c.decode(.seedIdleMode, default: 0)) ?? .global
        peerLimit = try c.decode(.peerLimit, default: 50)
        bandwidthPriority = Priority(rawValue: try c.decode(.bandwidthPriority, default: 0)) ?? .normal
        labels = try c.decode(.labels, default: [])
    }

    /// Whether piece `index` is present.
    public func hasPiece(_ index: Int) -> Bool {
        let byte = index / 8
        guard index >= 0, byte < pieces.count else { return false }
        return pieces[pieces.startIndex + byte] & (0x80 >> UInt8(index % 8)) != 0
    }

    /// Tracker announce URLs grouped by tier, in the format of the `trackerList` field.
    public var trackerList: String {
        Dictionary(grouping: trackers, by: \.tier)
            .sorted { $0.key < $1.key }
            .map { $0.value.map(\.announce).joined(separator: "\n") }
            .joined(separator: "\n\n")
    }
}

/// Partial update for `torrent-set`. Only non-`nil` values are sent.
public struct TorrentSettingsUpdate: Encodable, Sendable, Equatable {
    public var downloadLimit: Int?
    public var downloadLimited: Bool?
    public var uploadLimit: Int?
    public var uploadLimited: Bool?
    public var honorsSessionLimits: Bool?
    public var seedRatioLimit: Double?
    public var seedRatioMode: LimitMode?
    public var seedIdleLimit: Int?
    public var seedIdleMode: LimitMode?
    public var peerLimit: Int?
    public var bandwidthPriority: Priority?
    public var labels: [String]?
    public var filesWanted: [Int]?
    public var filesUnwanted: [Int]?
    public var priorityHigh: [Int]?
    public var priorityNormal: [Int]?
    public var priorityLow: [Int]?
    /// Whole tracker list (rpc-version 17 and later): tiers separated by blank lines.
    public var trackerList: String?
    /// Legacy tracker editing (before rpc-version 17).
    public var trackerAdd: [String]?
    public var trackerRemove: [Int]?
    public var trackerReplace: [(id: Int, announce: String)]?

    public init() {}

    public static func == (lhs: TorrentSettingsUpdate, rhs: TorrentSettingsUpdate) -> Bool {
        (try? JSONEncoder().encode(lhs)) == (try? JSONEncoder().encode(rhs))
    }

    enum CodingKeys: String, CodingKey {
        case downloadLimit, downloadLimited, uploadLimit, uploadLimited, honorsSessionLimits
        case seedRatioLimit, seedRatioMode, seedIdleLimit, seedIdleMode
        case peerLimit = "peer-limit"
        case bandwidthPriority, labels
        case filesWanted = "files-wanted"
        case filesUnwanted = "files-unwanted"
        case priorityHigh = "priority-high"
        case priorityNormal = "priority-normal"
        case priorityLow = "priority-low"
        case trackerList, trackerAdd, trackerRemove, trackerReplace
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(downloadLimit, forKey: .downloadLimit)
        try c.encodeIfPresent(downloadLimited, forKey: .downloadLimited)
        try c.encodeIfPresent(uploadLimit, forKey: .uploadLimit)
        try c.encodeIfPresent(uploadLimited, forKey: .uploadLimited)
        try c.encodeIfPresent(honorsSessionLimits, forKey: .honorsSessionLimits)
        try c.encodeIfPresent(seedRatioLimit, forKey: .seedRatioLimit)
        try c.encodeIfPresent(seedRatioMode, forKey: .seedRatioMode)
        try c.encodeIfPresent(seedIdleLimit, forKey: .seedIdleLimit)
        try c.encodeIfPresent(seedIdleMode, forKey: .seedIdleMode)
        try c.encodeIfPresent(peerLimit, forKey: .peerLimit)
        try c.encodeIfPresent(bandwidthPriority, forKey: .bandwidthPriority)
        try c.encodeIfPresent(labels, forKey: .labels)
        try c.encodeIfPresent(filesWanted, forKey: .filesWanted)
        try c.encodeIfPresent(filesUnwanted, forKey: .filesUnwanted)
        try c.encodeIfPresent(priorityHigh, forKey: .priorityHigh)
        try c.encodeIfPresent(priorityNormal, forKey: .priorityNormal)
        try c.encodeIfPresent(priorityLow, forKey: .priorityLow)
        try c.encodeIfPresent(trackerList, forKey: .trackerList)
        try c.encodeIfPresent(trackerAdd, forKey: .trackerAdd)
        try c.encodeIfPresent(trackerRemove, forKey: .trackerRemove)
        if let trackerReplace {
            // Flat list of alternating ids and URLs.
            var list = c.nestedUnkeyedContainer(forKey: .trackerReplace)
            for (id, announce) in trackerReplace {
                try list.encode(id)
                try list.encode(announce)
            }
        }
    }
}
