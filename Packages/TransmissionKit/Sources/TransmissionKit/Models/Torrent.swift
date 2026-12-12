import Foundation

/// One torrent as returned by `torrent-get`.
///
/// Only the fields listed in ``Torrent/listFields`` are fetched for the list; any field the
/// daemon did not return gets a neutral default.
public struct Torrent: Identifiable, Hashable, Sendable, Decodable {
    public enum Status: Int, Sendable, Hashable, Comparable, CaseIterable {
        case stopped = 0
        case checkWait = 1
        case check = 2
        case downloadWait = 3
        case download = 4
        case seedWait = 5
        case seed = 6

        public static func < (lhs: Status, rhs: Status) -> Bool { lhs.rawValue < rhs.rawValue }

        /// Queued, waiting for verification, download or seeding slots.
        public var isWaiting: Bool { self == .checkWait || self == .downloadWait || self == .seedWait }
    }

    /// Value of the `error` field.
    public enum ErrorKind: Int, Sendable, Hashable {
        case none = 0
        case trackerWarning = 1
        case trackerError = 2
        case localError = 3
    }

    public struct Tracker: Hashable, Sendable, Decodable {
        public var id: Int
        public var announce: String
        public var tier: Int

        public init(id: Int, announce: String, tier: Int) {
            self.id = id
            self.announce = announce
            self.tier = tier
        }

        /// Host name of the announce URL, e.g. `tracker.example.org`.
        public var host: String {
            URLComponents(string: announce)?.host ?? announce
        }
    }

    public var id: Int
    public var hashString: String
    public var name: String
    public var status: Status
    public var error: ErrorKind
    public var errorString: String

    public var totalSize: Int64
    public var sizeWhenDone: Int64
    public var leftUntilDone: Int64
    public var haveValid: Int64
    public var downloadedEver: Int64
    public var uploadedEver: Int64
    public var corruptEver: Int64

    public var percentDone: Double
    public var recheckProgress: Double
    public var metadataPercentComplete: Double
    /// Upload ratio; `-1` means "not available", `-2` means "infinite".
    public var uploadRatio: Double

    /// Bytes per second.
    public var rateDownload: Int64
    public var rateUpload: Int64
    /// Seconds; `-1` means "not available", `-2` means "unknown".
    public var eta: Int

    public var peersConnected: Int
    public var peersSendingToUs: Int
    public var peersGettingFromUs: Int

    public var downloadDir: String
    public var addedDate: Date?
    public var doneDate: Date?
    public var activityDate: Date?
    public var secondsSeeding: Int

    public var queuePosition: Int
    public var bandwidthPriority: Int
    public var isFinished: Bool
    public var isStalled: Bool
    public var isPrivate: Bool
    public var labels: [String]
    public var trackers: [Tracker]

    public var comment: String
    public var creator: String
    public var dateCreated: Date?
    public var magnetLink: String
    public var pieceCount: Int
    public var pieceSize: Int64

    /// Fields requested for the torrent list and the general information pane.
    public static let listFields: [String] = [
        "id", "hashString", "name", "status", "error", "errorString",
        "totalSize", "sizeWhenDone", "leftUntilDone", "haveValid", "downloadedEver", "uploadedEver", "corruptEver",
        "percentDone", "recheckProgress", "metadataPercentComplete", "uploadRatio",
        "rateDownload", "rateUpload", "eta",
        "peersConnected", "peersSendingToUs", "peersGettingFromUs",
        "downloadDir", "addedDate", "doneDate", "activityDate", "secondsSeeding",
        "queuePosition", "bandwidthPriority", "isFinished", "isStalled", "isPrivate", "labels", "trackers",
        "comment", "creator", "dateCreated", "magnetLink", "pieceCount", "pieceSize",
    ]

    enum CodingKeys: String, CodingKey {
        case id, hashString, name, status, error, errorString
        case totalSize, sizeWhenDone, leftUntilDone, haveValid, downloadedEver, uploadedEver, corruptEver
        case percentDone, recheckProgress, metadataPercentComplete, uploadRatio
        case rateDownload, rateUpload, eta
        case peersConnected, peersSendingToUs, peersGettingFromUs
        case downloadDir, addedDate, doneDate, activityDate, secondsSeeding
        case queuePosition, bandwidthPriority, isFinished, isStalled, isPrivate, labels, trackers
        case comment, creator, dateCreated, magnetLink, pieceCount, pieceSize
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        hashString = try c.decode(.hashString, default: "")
        name = try c.decode(.name, default: "")
        status = Status(rawValue: try c.decode(.status, default: 0)) ?? .stopped
        error = ErrorKind(rawValue: try c.decode(.error, default: 0)) ?? .localError
        errorString = try c.decode(.errorString, default: "")

        totalSize = try c.decode(.totalSize, default: 0)
        sizeWhenDone = try c.decode(.sizeWhenDone, default: 0)
        leftUntilDone = try c.decode(.leftUntilDone, default: 0)
        haveValid = try c.decode(.haveValid, default: 0)
        downloadedEver = try c.decode(.downloadedEver, default: 0)
        uploadedEver = try c.decode(.uploadedEver, default: 0)
        corruptEver = try c.decode(.corruptEver, default: 0)

        percentDone = try c.decode(.percentDone, default: 0)
        recheckProgress = try c.decode(.recheckProgress, default: 0)
        metadataPercentComplete = try c.decode(.metadataPercentComplete, default: 1)
        uploadRatio = try c.decode(.uploadRatio, default: -1)

        rateDownload = try c.decode(.rateDownload, default: 0)
        rateUpload = try c.decode(.rateUpload, default: 0)
        eta = try c.decode(.eta, default: -1)

        peersConnected = try c.decode(.peersConnected, default: 0)
        peersSendingToUs = try c.decode(.peersSendingToUs, default: 0)
        peersGettingFromUs = try c.decode(.peersGettingFromUs, default: 0)

        downloadDir = try c.decode(.downloadDir, default: "")
        addedDate = try c.decodeTimestamp(.addedDate)
        doneDate = try c.decodeTimestamp(.doneDate)
        activityDate = try c.decodeTimestamp(.activityDate)
        secondsSeeding = try c.decode(.secondsSeeding, default: 0)

        queuePosition = try c.decode(.queuePosition, default: 0)
        bandwidthPriority = try c.decode(.bandwidthPriority, default: 0)
        isFinished = try c.decode(.isFinished, default: false)
        isStalled = try c.decode(.isStalled, default: false)
        isPrivate = try c.decode(.isPrivate, default: false)
        labels = try c.decode(.labels, default: [])
        trackers = try c.decode(.trackers, default: [])

        comment = try c.decode(.comment, default: "")
        creator = try c.decode(.creator, default: "")
        dateCreated = try c.decodeTimestamp(.dateCreated)
        magnetLink = try c.decode(.magnetLink, default: "")
        pieceCount = try c.decode(.pieceCount, default: 0)
        pieceSize = try c.decode(.pieceSize, default: 0)
    }
}

// MARK: - Derived values

extension Torrent {
    /// Transferring data in either direction (transgui's definition of "active").
    public var isActive: Bool { rateDownload > 0 || rateUpload > 0 }

    /// All wanted data is present.
    public var isComplete: Bool { leftUntilDone == 0 && metadataPercentComplete >= 1 }

    public var hasError: Bool { error != .none }

    /// Still fetching the metadata of a magnet link.
    public var isFetchingMetadata: Bool { metadataPercentComplete < 1 }

    /// Download directory without a trailing slash, used for folder grouping.
    public var normalizedDownloadDir: String {
        var dir = downloadDir
        while dir.count > 1, dir.hasSuffix("/") { dir.removeLast() }
        return dir
    }

    /// Distinct tracker hosts, in tier order.
    public var trackerHosts: [String] {
        var seen = Set<String>()
        return trackers.sorted { $0.tier < $1.tier }.map(\.host).filter { seen.insert($0).inserted }
    }

    /// Sort key that places unknown ETAs (negative values) last.
    public var etaSortKey: Int { eta < 0 ? Int.max : eta }

    /// Sort key that places "infinite" ratios first and unavailable ratios last.
    public var ratioSortKey: Double {
        switch uploadRatio {
        case -2: .infinity
        case ..<0: -1
        default: uploadRatio
        }
    }

    /// Sort key for the "added" column.
    public var addedSortKey: Double { addedDate?.timeIntervalSince1970 ?? 0 }
}
