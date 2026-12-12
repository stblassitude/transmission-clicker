import Foundation

/// Daemon settings as returned by `session-get`.
///
/// Speed limits are in kB/s (Transmission's `units.speed-bytes`, normally 1000).
public struct Session: Hashable, Sendable, Decodable {
    public var version: String
    public var rpcVersion: Int
    public var rpcVersionMinimum: Int

    public var downloadDir: String
    public var incompleteDir: String
    public var incompleteDirEnabled: Bool
    public var renamePartialFiles: Bool
    public var startAddedTorrents: Bool
    public var cacheSizeMB: Int

    public var peerPort: Int
    public var peerPortRandomOnStart: Bool
    public var portForwardingEnabled: Bool
    public var encryption: String
    public var peerLimitGlobal: Int
    public var peerLimitPerTorrent: Int
    public var pexEnabled: Bool
    public var dhtEnabled: Bool
    public var lpdEnabled: Bool
    public var utpEnabled: Bool
    public var blocklistEnabled: Bool
    public var blocklistURL: String
    public var blocklistSize: Int

    public var speedLimitDown: Int
    public var speedLimitDownEnabled: Bool
    public var speedLimitUp: Int
    public var speedLimitUpEnabled: Bool
    public var altSpeedDown: Int
    public var altSpeedUp: Int
    public var altSpeedEnabled: Bool
    public var altSpeedTimeEnabled: Bool
    /// Minutes after midnight.
    public var altSpeedTimeBegin: Int
    /// Minutes after midnight.
    public var altSpeedTimeEnd: Int
    /// Bit mask, Sunday = 1 … Saturday = 64.
    public var altSpeedTimeDay: Int

    public var seedRatioLimit: Double
    public var seedRatioLimited: Bool
    public var idleSeedingLimit: Int
    public var idleSeedingLimitEnabled: Bool

    public var downloadQueueEnabled: Bool
    public var downloadQueueSize: Int
    public var seedQueueEnabled: Bool
    public var seedQueueSize: Int
    public var queueStalledEnabled: Bool
    public var queueStalledMinutes: Int

    enum CodingKeys: String, CodingKey {
        case version
        case rpcVersion = "rpc-version"
        case rpcVersionMinimum = "rpc-version-minimum"
        case downloadDir = "download-dir"
        case incompleteDir = "incomplete-dir"
        case incompleteDirEnabled = "incomplete-dir-enabled"
        case renamePartialFiles = "rename-partial-files"
        case startAddedTorrents = "start-added-torrents"
        case cacheSizeMB = "cache-size-mb"
        case peerPort = "peer-port"
        case peerPortRandomOnStart = "peer-port-random-on-start"
        case portForwardingEnabled = "port-forwarding-enabled"
        case encryption
        case peerLimitGlobal = "peer-limit-global"
        case peerLimitPerTorrent = "peer-limit-per-torrent"
        case pexEnabled = "pex-enabled"
        case dhtEnabled = "dht-enabled"
        case lpdEnabled = "lpd-enabled"
        case utpEnabled = "utp-enabled"
        case blocklistEnabled = "blocklist-enabled"
        case blocklistURL = "blocklist-url"
        case blocklistSize = "blocklist-size"
        case speedLimitDown = "speed-limit-down"
        case speedLimitDownEnabled = "speed-limit-down-enabled"
        case speedLimitUp = "speed-limit-up"
        case speedLimitUpEnabled = "speed-limit-up-enabled"
        case altSpeedDown = "alt-speed-down"
        case altSpeedUp = "alt-speed-up"
        case altSpeedEnabled = "alt-speed-enabled"
        case altSpeedTimeEnabled = "alt-speed-time-enabled"
        case altSpeedTimeBegin = "alt-speed-time-begin"
        case altSpeedTimeEnd = "alt-speed-time-end"
        case altSpeedTimeDay = "alt-speed-time-day"
        case seedRatioLimit
        case seedRatioLimited
        case idleSeedingLimit = "idle-seeding-limit"
        case idleSeedingLimitEnabled = "idle-seeding-limit-enabled"
        case downloadQueueEnabled = "download-queue-enabled"
        case downloadQueueSize = "download-queue-size"
        case seedQueueEnabled = "seed-queue-enabled"
        case seedQueueSize = "seed-queue-size"
        case queueStalledEnabled = "queue-stalled-enabled"
        case queueStalledMinutes = "queue-stalled-minutes"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(.version, default: "")
        rpcVersion = try c.decode(.rpcVersion, default: 0)
        rpcVersionMinimum = try c.decode(.rpcVersionMinimum, default: 0)
        downloadDir = try c.decode(.downloadDir, default: "")
        incompleteDir = try c.decode(.incompleteDir, default: "")
        incompleteDirEnabled = try c.decode(.incompleteDirEnabled, default: false)
        renamePartialFiles = try c.decode(.renamePartialFiles, default: false)
        startAddedTorrents = try c.decode(.startAddedTorrents, default: true)
        cacheSizeMB = try c.decode(.cacheSizeMB, default: 4)
        peerPort = try c.decode(.peerPort, default: 51413)
        peerPortRandomOnStart = try c.decode(.peerPortRandomOnStart, default: false)
        portForwardingEnabled = try c.decode(.portForwardingEnabled, default: false)
        encryption = try c.decode(.encryption, default: "preferred")
        peerLimitGlobal = try c.decode(.peerLimitGlobal, default: 200)
        peerLimitPerTorrent = try c.decode(.peerLimitPerTorrent, default: 50)
        pexEnabled = try c.decode(.pexEnabled, default: true)
        dhtEnabled = try c.decode(.dhtEnabled, default: true)
        lpdEnabled = try c.decode(.lpdEnabled, default: false)
        utpEnabled = try c.decode(.utpEnabled, default: true)
        blocklistEnabled = try c.decode(.blocklistEnabled, default: false)
        blocklistURL = try c.decode(.blocklistURL, default: "")
        blocklistSize = try c.decode(.blocklistSize, default: 0)
        speedLimitDown = try c.decode(.speedLimitDown, default: 100)
        speedLimitDownEnabled = try c.decode(.speedLimitDownEnabled, default: false)
        speedLimitUp = try c.decode(.speedLimitUp, default: 100)
        speedLimitUpEnabled = try c.decode(.speedLimitUpEnabled, default: false)
        altSpeedDown = try c.decode(.altSpeedDown, default: 50)
        altSpeedUp = try c.decode(.altSpeedUp, default: 50)
        altSpeedEnabled = try c.decode(.altSpeedEnabled, default: false)
        altSpeedTimeEnabled = try c.decode(.altSpeedTimeEnabled, default: false)
        altSpeedTimeBegin = try c.decode(.altSpeedTimeBegin, default: 540)
        altSpeedTimeEnd = try c.decode(.altSpeedTimeEnd, default: 1020)
        altSpeedTimeDay = try c.decode(.altSpeedTimeDay, default: 127)
        seedRatioLimit = try c.decode(.seedRatioLimit, default: 2)
        seedRatioLimited = try c.decode(.seedRatioLimited, default: false)
        idleSeedingLimit = try c.decode(.idleSeedingLimit, default: 30)
        idleSeedingLimitEnabled = try c.decode(.idleSeedingLimitEnabled, default: false)
        downloadQueueEnabled = try c.decode(.downloadQueueEnabled, default: true)
        downloadQueueSize = try c.decode(.downloadQueueSize, default: 5)
        seedQueueEnabled = try c.decode(.seedQueueEnabled, default: false)
        seedQueueSize = try c.decode(.seedQueueSize, default: 10)
        queueStalledEnabled = try c.decode(.queueStalledEnabled, default: true)
        queueStalledMinutes = try c.decode(.queueStalledMinutes, default: 30)
    }
}

/// Partial update for `session-set`. Only non-`nil` values are sent.
public struct SessionUpdate: Encodable, Sendable, Equatable {
    public var downloadDir: String?
    public var incompleteDir: String?
    public var incompleteDirEnabled: Bool?
    public var renamePartialFiles: Bool?
    public var startAddedTorrents: Bool?
    public var cacheSizeMB: Int?
    public var peerPort: Int?
    public var peerPortRandomOnStart: Bool?
    public var portForwardingEnabled: Bool?
    public var encryption: String?
    public var peerLimitGlobal: Int?
    public var peerLimitPerTorrent: Int?
    public var pexEnabled: Bool?
    public var dhtEnabled: Bool?
    public var lpdEnabled: Bool?
    public var utpEnabled: Bool?
    public var blocklistEnabled: Bool?
    public var blocklistURL: String?
    public var speedLimitDown: Int?
    public var speedLimitDownEnabled: Bool?
    public var speedLimitUp: Int?
    public var speedLimitUpEnabled: Bool?
    public var altSpeedDown: Int?
    public var altSpeedUp: Int?
    public var altSpeedEnabled: Bool?
    public var altSpeedTimeEnabled: Bool?
    public var altSpeedTimeBegin: Int?
    public var altSpeedTimeEnd: Int?
    public var altSpeedTimeDay: Int?
    public var seedRatioLimit: Double?
    public var seedRatioLimited: Bool?
    public var idleSeedingLimit: Int?
    public var idleSeedingLimitEnabled: Bool?
    public var downloadQueueEnabled: Bool?
    public var downloadQueueSize: Int?
    public var seedQueueEnabled: Bool?
    public var seedQueueSize: Int?
    public var queueStalledEnabled: Bool?
    public var queueStalledMinutes: Int?

    public init() {}

    enum CodingKeys: String, CodingKey {
        case downloadDir = "download-dir"
        case incompleteDir = "incomplete-dir"
        case incompleteDirEnabled = "incomplete-dir-enabled"
        case renamePartialFiles = "rename-partial-files"
        case startAddedTorrents = "start-added-torrents"
        case cacheSizeMB = "cache-size-mb"
        case peerPort = "peer-port"
        case peerPortRandomOnStart = "peer-port-random-on-start"
        case portForwardingEnabled = "port-forwarding-enabled"
        case encryption
        case peerLimitGlobal = "peer-limit-global"
        case peerLimitPerTorrent = "peer-limit-per-torrent"
        case pexEnabled = "pex-enabled"
        case dhtEnabled = "dht-enabled"
        case lpdEnabled = "lpd-enabled"
        case utpEnabled = "utp-enabled"
        case blocklistEnabled = "blocklist-enabled"
        case blocklistURL = "blocklist-url"
        case speedLimitDown = "speed-limit-down"
        case speedLimitDownEnabled = "speed-limit-down-enabled"
        case speedLimitUp = "speed-limit-up"
        case speedLimitUpEnabled = "speed-limit-up-enabled"
        case altSpeedDown = "alt-speed-down"
        case altSpeedUp = "alt-speed-up"
        case altSpeedEnabled = "alt-speed-enabled"
        case altSpeedTimeEnabled = "alt-speed-time-enabled"
        case altSpeedTimeBegin = "alt-speed-time-begin"
        case altSpeedTimeEnd = "alt-speed-time-end"
        case altSpeedTimeDay = "alt-speed-time-day"
        case seedRatioLimit
        case seedRatioLimited
        case idleSeedingLimit = "idle-seeding-limit"
        case idleSeedingLimitEnabled = "idle-seeding-limit-enabled"
        case downloadQueueEnabled = "download-queue-enabled"
        case downloadQueueSize = "download-queue-size"
        case seedQueueEnabled = "seed-queue-enabled"
        case seedQueueSize = "seed-queue-size"
        case queueStalledEnabled = "queue-stalled-enabled"
        case queueStalledMinutes = "queue-stalled-minutes"
    }
}

/// Result of `session-stats`.
public struct SessionStats: Hashable, Sendable, Decodable {
    public struct Totals: Hashable, Sendable, Decodable {
        public var uploadedBytes: Int64
        public var downloadedBytes: Int64
        public var filesAdded: Int
        public var sessionCount: Int
        public var secondsActive: Int

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            uploadedBytes = try c.decode(.uploadedBytes, default: 0)
            downloadedBytes = try c.decode(.downloadedBytes, default: 0)
            filesAdded = try c.decode(.filesAdded, default: 0)
            sessionCount = try c.decode(.sessionCount, default: 0)
            secondsActive = try c.decode(.secondsActive, default: 0)
        }

        enum CodingKeys: String, CodingKey {
            case uploadedBytes, downloadedBytes, filesAdded, sessionCount, secondsActive
        }
    }

    public var activeTorrentCount: Int
    public var pausedTorrentCount: Int
    public var torrentCount: Int
    /// Bytes per second.
    public var downloadSpeed: Int64
    /// Bytes per second.
    public var uploadSpeed: Int64
    public var current: Totals?
    public var cumulative: Totals?

    enum CodingKeys: String, CodingKey {
        case activeTorrentCount, pausedTorrentCount, torrentCount, downloadSpeed, uploadSpeed
        case current = "current-stats"
        case cumulative = "cumulative-stats"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        activeTorrentCount = try c.decode(.activeTorrentCount, default: 0)
        pausedTorrentCount = try c.decode(.pausedTorrentCount, default: 0)
        torrentCount = try c.decode(.torrentCount, default: 0)
        downloadSpeed = try c.decode(.downloadSpeed, default: 0)
        uploadSpeed = try c.decode(.uploadSpeed, default: 0)
        current = try c.decodeIfPresent(Totals.self, forKey: .current)
        cumulative = try c.decodeIfPresent(Totals.self, forKey: .cumulative)
    }
}

/// Result of `free-space`.
public struct FreeSpace: Hashable, Sendable, Decodable {
    public var path: String
    public var sizeBytes: Int64
    /// Total size of the volume; only reported by Transmission 4.0 and later.
    public var totalSize: Int64?

    enum CodingKeys: String, CodingKey {
        case path
        case sizeBytes = "size-bytes"
        case totalSize = "total_size"
    }
}

extension SessionUpdate {
    /// The changes needed to turn `old` into `new`; unchanged settings are left out.
    public init(from old: Session, to new: Session) {
        self.init()
        func diff<T: Equatable>(_ keyPath: KeyPath<Session, T>) -> T? {
            old[keyPath: keyPath] == new[keyPath: keyPath] ? nil : new[keyPath: keyPath]
        }
        downloadDir = diff(\.downloadDir)
        incompleteDir = diff(\.incompleteDir)
        incompleteDirEnabled = diff(\.incompleteDirEnabled)
        renamePartialFiles = diff(\.renamePartialFiles)
        startAddedTorrents = diff(\.startAddedTorrents)
        cacheSizeMB = diff(\.cacheSizeMB)
        peerPort = diff(\.peerPort)
        peerPortRandomOnStart = diff(\.peerPortRandomOnStart)
        portForwardingEnabled = diff(\.portForwardingEnabled)
        encryption = diff(\.encryption)
        peerLimitGlobal = diff(\.peerLimitGlobal)
        peerLimitPerTorrent = diff(\.peerLimitPerTorrent)
        pexEnabled = diff(\.pexEnabled)
        dhtEnabled = diff(\.dhtEnabled)
        lpdEnabled = diff(\.lpdEnabled)
        utpEnabled = diff(\.utpEnabled)
        blocklistEnabled = diff(\.blocklistEnabled)
        blocklistURL = diff(\.blocklistURL)
        speedLimitDown = diff(\.speedLimitDown)
        speedLimitDownEnabled = diff(\.speedLimitDownEnabled)
        speedLimitUp = diff(\.speedLimitUp)
        speedLimitUpEnabled = diff(\.speedLimitUpEnabled)
        altSpeedDown = diff(\.altSpeedDown)
        altSpeedUp = diff(\.altSpeedUp)
        altSpeedEnabled = diff(\.altSpeedEnabled)
        altSpeedTimeEnabled = diff(\.altSpeedTimeEnabled)
        altSpeedTimeBegin = diff(\.altSpeedTimeBegin)
        altSpeedTimeEnd = diff(\.altSpeedTimeEnd)
        altSpeedTimeDay = diff(\.altSpeedTimeDay)
        seedRatioLimit = diff(\.seedRatioLimit)
        seedRatioLimited = diff(\.seedRatioLimited)
        idleSeedingLimit = diff(\.idleSeedingLimit)
        idleSeedingLimitEnabled = diff(\.idleSeedingLimitEnabled)
        downloadQueueEnabled = diff(\.downloadQueueEnabled)
        downloadQueueSize = diff(\.downloadQueueSize)
        seedQueueEnabled = diff(\.seedQueueEnabled)
        seedQueueSize = diff(\.seedQueueSize)
        queueStalledEnabled = diff(\.queueStalledEnabled)
        queueStalledMinutes = diff(\.queueStalledMinutes)
    }

    /// `true` if nothing would be changed.
    public var isEmpty: Bool {
        (try? JSONEncoder().encode(self)) == Data("{}".utf8)
    }
}
