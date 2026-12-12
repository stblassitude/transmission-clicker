import Foundation

/// A simulated Transmission daemon speaking the classic RPC protocol (rpc-version 17).
///
/// Simulation advances lazily: every request first applies the time elapsed since the previous
/// one, so no timer is needed. All state is protected by a lock; the HTTP layer may call in from
/// any thread.
public final class MockDaemon: @unchecked Sendable {
    public static let rpcVersion = 17

    private let lock = NSLock()
    private var torrents: [MockTorrent]
    private var removedTorrents: [(id: Int, date: Date)] = []
    private var nextID: Int
    private var settings: [String: Any]
    private var lastTick: Date
    private let startDate: Date
    private var currentSessionID: String
    private var sessionIDDate: Date
    private var cumulativeUploaded: Int64 = 812_000_000_000
    private var cumulativeDownloaded: Int64 = 1_934_000_000_000
    private var sessionUploaded: Int64 = 0
    private var sessionDownloaded: Int64 = 0
    private var filesAdded = 0

    /// When set, the session id changes after this many seconds, to exercise the 409 handshake.
    public var sessionIDLifetime: TimeInterval? {
        get { lock.withLock { _sessionIDLifetime } }
        set { lock.withLock { _sessionIDLifetime = newValue } }
    }
    private var _sessionIDLifetime: TimeInterval?

    /// Torrents with changes newer than this count as "recently active" (Transmission uses 60 s).
    static let recentlyActiveWindow: TimeInterval = 60

    public init(sampleData: Bool = true, now: Date = Date()) {
        torrents = sampleData ? MockTorrent.samples(now: now) : []
        nextID = (torrents.map(\.id).max() ?? 0) + 1
        lastTick = now
        startDate = now
        currentSessionID = Self.makeSessionID()
        sessionIDDate = now
        settings = Self.defaultSettings
        for index in torrents.indices { torrents[index].lastChange = now }
    }

    /// The session id clients must send in `X-Transmission-Session-Id`.
    public func sessionID(now: Date = Date()) -> String {
        lock.withLock {
            if let lifetime = _sessionIDLifetime, now.timeIntervalSince(sessionIDDate) > lifetime {
                currentSessionID = Self.makeSessionID()
                sessionIDDate = now
            }
            return currentSessionID
        }
    }

    public var torrentCount: Int { lock.withLock { torrents.count } }

    /// Handles one RPC request body and returns the response body, plus the method name for logging.
    public func handle(requestBody: Data, now: Date = Date()) -> (response: Data, method: String?) {
        lock.withLock {
            advance(to: now)
            guard let request = try? JSONSerialization.jsonObject(with: requestBody) as? [String: Any],
                  let method = request["method"] as? String
            else {
                return (Self.encode(["result": "invalid or corrupt request", "arguments": [String: Any]()]), nil)
            }
            let arguments = request["arguments"] as? [String: Any] ?? [:]
            let (result, responseArguments) = dispatch(method: method, arguments: arguments, now: now)
            var response: [String: Any] = ["result": result, "arguments": responseArguments]
            if let tag = request["tag"] { response["tag"] = tag }
            return (Self.encode(response), method)
        }
    }

    private static func encode(_ object: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data("{}".utf8)
    }

    private static func makeSessionID() -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        return String((0..<48).map { _ in alphabet.randomElement()! })
    }

    // MARK: - Dispatch

    private func dispatch(method: String, arguments: [String: Any], now: Date) -> (String, [String: Any]) {
        switch method {
        case "session-get": return ("success", sessionGet(arguments))
        case "session-set": return sessionSet(arguments)
        case "session-stats": return ("success", sessionStats(now: now))
        case "session-close": return ("success", [:])
        case "torrent-get": return ("success", torrentGet(arguments, now: now))
        case "torrent-set": return torrentSet(arguments, now: now)
        case "torrent-add": return torrentAdd(arguments, now: now)
        case "torrent-remove": return ("success", torrentRemove(arguments, now: now))
        case "torrent-start": return ("success", start(arguments, now: now, bypassQueue: false))
        case "torrent-start-now": return ("success", start(arguments, now: now, bypassQueue: true))
        case "torrent-stop": return ("success", stop(arguments, now: now))
        case "torrent-verify": return ("success", verify(arguments, now: now))
        case "torrent-reannounce": return ("success", touch(arguments, now: now))
        case "torrent-set-location": return torrentSetLocation(arguments, now: now)
        case "torrent-rename-path": return torrentRenamePath(arguments, now: now)
        case "queue-move-top", "queue-move-up", "queue-move-down", "queue-move-bottom":
            return ("success", queueMove(method, arguments, now: now))
        case "free-space": return freeSpace(arguments)
        case "port-test": return ("success", ["port-is-open": true, "ip_protocol": "ipv4"])
        case "blocklist-update":
            settings["blocklist-size"] = 412_337
            return ("success", ["blocklist-size": 412_337])
        default:
            return ("method name not recognized", [:])
        }
    }

    // MARK: - Torrent selection

    /// Indices of the torrents selected by the `ids` argument; all torrents if it is absent.
    private func selectedIndices(_ arguments: [String: Any], now: Date) -> [Int] {
        guard let raw = arguments["ids"] else { return Array(torrents.indices) }
        if let string = raw as? String {
            if string == "recently-active" {
                let cutoff = now.addingTimeInterval(-Self.recentlyActiveWindow)
                return torrents.indices.filter { torrents[$0].lastChange >= cutoff }
            }
            return torrents.indices.filter { torrents[$0].hashString == string.lowercased() }
        }
        if let number = raw as? Int {
            return torrents.indices.filter { torrents[$0].id == number }
        }
        if let list = raw as? [Any] {
            var ids = Set<Int>()
            var hashes = Set<String>()
            for item in list {
                if let id = item as? Int { ids.insert(id) }
                if let hash = item as? String { hashes.insert(hash.lowercased()) }
            }
            return torrents.indices.filter { ids.contains(torrents[$0].id) || hashes.contains(torrents[$0].hashString) }
        }
        return []
    }

    // MARK: - Torrent methods

    private func torrentGet(_ arguments: [String: Any], now: Date) -> [String: Any] {
        let fields = arguments["fields"] as? [String] ?? ["id", "name"]
        let indices = selectedIndices(arguments, now: now)
        var result: [String: Any]
        if (arguments["format"] as? String) == "table" {
            var rows: [[Any]] = [fields]
            for index in indices {
                rows.append(fields.map { torrents[index].value(for: $0, now: now) ?? NSNull() })
            }
            result = ["torrents": rows]
        } else {
            result = ["torrents": indices.map { index in
                var object: [String: Any] = [:]
                for field in fields {
                    if let value = torrents[index].value(for: field, now: now) { object[field] = value }
                }
                return object
            }]
        }
        if (arguments["ids"] as? String) == "recently-active" {
            let cutoff = now.addingTimeInterval(-Self.recentlyActiveWindow)
            result["removed"] = removedTorrents.filter { $0.date >= cutoff }.map(\.id)
        }
        return result
    }

    private func torrentSet(_ arguments: [String: Any], now: Date) -> (String, [String: Any]) {
        for index in selectedIndices(arguments, now: now) {
            var torrent = torrents[index]
            for (key, value) in arguments where key != "ids" {
                let fileIndices = (value as? [Int]) ?? []
                let targets = fileIndices.isEmpty ? Array(torrent.files.indices) : fileIndices.filter { torrent.files.indices.contains($0) }
                switch key {
                case "labels": torrent.labels = value as? [String] ?? []
                case "bandwidthPriority": torrent.bandwidthPriority = value as? Int ?? 0
                case "files-wanted": for i in targets { torrent.files[i].wanted = true }
                case "files-unwanted": for i in targets { torrent.files[i].wanted = false }
                case "priority-high": for i in targets { torrent.files[i].priority = 1 }
                case "priority-normal": for i in targets { torrent.files[i].priority = 0 }
                case "priority-low": for i in targets { torrent.files[i].priority = -1 }
                case "trackerAdd": torrent.trackers += value as? [String] ?? []
                case "trackerRemove":
                    let remove = Set(value as? [Int] ?? [])
                    torrent.trackers = torrent.trackers.enumerated().filter { !remove.contains($0.offset) }.map(\.element)
                case "trackerReplace":
                    if let pair = value as? [Any], pair.count == 2, let i = pair[0] as? Int, let url = pair[1] as? String,
                       torrent.trackers.indices.contains(i) {
                        torrent.trackers[i] = url
                    }
                case "trackerList":
                    torrent.trackers = (value as? String ?? "").split(whereSeparator: \.isNewline).map(String.init)
                case "queuePosition":
                    torrent.queuePosition = value as? Int ?? torrent.queuePosition
                case "location":
                    torrent.downloadDir = value as? String ?? torrent.downloadDir
                default:
                    torrent.settings[key] = value
                }
            }
            torrent.have = min(torrent.have, torrent.sizeWhenDone)
            torrent.lastChange = now
            torrents[index] = torrent
        }
        normalizeQueue()
        return ("success", [:])
    }

    private func torrentAdd(_ arguments: [String: Any], now: Date) -> (String, [String: Any]) {
        var name: String
        var hash: String
        var isMagnet = false
        var metainfoFiles: [MockTorrent.File] = []
        if let filename = arguments["filename"] as? String, !filename.isEmpty {
            if filename.lowercased().hasPrefix("magnet:") {
                let items = URLComponents(string: filename)?.queryItems ?? []
                guard let xt = items.first(where: { $0.name == "xt" })?.value,
                      xt.lowercased().hasPrefix("urn:btih:")
                else { return ("invalid or corrupt torrent file", [:]) }
                hash = String(xt.dropFirst("urn:btih:".count)).lowercased()
                name = items.first(where: { $0.name == "dn" })?.value ?? hash
                isMagnet = true
            } else {
                let url = URL(string: filename)
                name = url?.deletingPathExtension().lastPathComponent ?? filename
                hash = Self.fnvHash(Data(filename.utf8))
            }
        } else if let metainfo = arguments["metainfo"] as? String, let data = Data(base64Encoded: metainfo) {
            guard let info = MockBencode.decode(data)?["info"], let infoName = info["name"]?.string else {
                return ("invalid or corrupt torrent file", [:])
            }
            name = infoName
            hash = Self.fnvHash(data)
            if case .list(let entries)? = info["files"] {
                metainfoFiles = entries.compactMap { entry in
                    guard case .list(let parts)? = entry["path"], let length = entry["length"]?.int else { return nil }
                    return MockTorrent.File(name: ([infoName] + parts.compactMap(\.string)).joined(separator: "/"), length: length)
                }
            } else if let length = info["length"]?.int {
                metainfoFiles = [MockTorrent.File(name: infoName, length: length)]
            }
        } else {
            return ("no filename or metainfo specified", [:])
        }

        if let existing = torrents.first(where: { $0.hashString == hash }) {
            return ("success", ["torrent-duplicate": ["id": existing.id, "name": existing.name, "hashString": existing.hashString]])
        }

        let paused = arguments["paused"] as? Bool ?? !(settings["start-added-torrents"] as? Bool ?? true)
        let size = Int64.random(in: 50_000_000...4_000_000_000)
        var torrent = MockTorrent(
            id: nextID,
            hashString: hash,
            name: name,
            files: [.init(name: name, length: size)],
            pieceSize: 1_000_000,
            status: paused ? .stopped : .download,
            have: 0,
            downloadDir: arguments["download-dir"] as? String ?? settings["download-dir"] as? String ?? "/data/downloads",
            labels: arguments["labels"] as? [String] ?? [],
            trackers: ["udp://open.tracker.example:1337/announce"],
            addedDate: Int(now.timeIntervalSince1970),
            dateCreated: Int(now.timeIntervalSince1970) - 86_400,
            comment: "",
            isPrivate: false,
            queuePosition: torrents.count,
            baseDownloadRate: Int64.random(in: 500_000...5_000_000),
            baseUploadRate: Int64.random(in: 20_000...300_000)
        )
        if isMagnet { torrent.metadataPercentComplete = 0 }
        if !metainfoFiles.isEmpty { torrent.files = metainfoFiles }
        for key in ["files-unwanted", "files-wanted", "priority-high", "priority-low", "priority-normal"] {
            for index in arguments[key] as? [Int] ?? [] where torrent.files.indices.contains(index) {
                switch key {
                case "files-unwanted": torrent.files[index].wanted = false
                case "files-wanted": torrent.files[index].wanted = true
                case "priority-high": torrent.files[index].priority = 1
                case "priority-low": torrent.files[index].priority = -1
                default: torrent.files[index].priority = 0
                }
            }
        }
        if let peerLimit = arguments["peer-limit"] { torrent.settings["peer-limit"] = peerLimit }
        if let priority = arguments["bandwidthPriority"] as? Int { torrent.bandwidthPriority = priority }
        torrent.lastChange = now
        nextID += 1
        filesAdded += 1
        torrents.append(torrent)
        return ("success", ["torrent-added": ["id": torrent.id, "name": torrent.name, "hashString": torrent.hashString]])
    }

    private func torrentRemove(_ arguments: [String: Any], now: Date) -> [String: Any] {
        let indices = Set(selectedIndices(arguments, now: now))
        for index in indices { removedTorrents.append((torrents[index].id, now)) }
        torrents = torrents.enumerated().filter { !indices.contains($0.offset) }.map(\.element)
        removedTorrents.removeAll { now.timeIntervalSince($0.date) > Self.recentlyActiveWindow * 2 }
        normalizeQueue()
        return [:]
    }

    private func start(_ arguments: [String: Any], now: Date, bypassQueue: Bool) -> [String: Any] {
        for index in selectedIndices(arguments, now: now) where torrents[index].status == .stopped || bypassQueue {
            let complete = torrents[index].isComplete
            if bypassQueue {
                torrents[index].status = complete ? .seed : .download
            } else {
                torrents[index].status = complete ? .seedWait : .downloadWait
            }
            torrents[index].startDate = Int(now.timeIntervalSince1970)
            torrents[index].lastChange = now
        }
        processQueues()
        return [:]
    }

    private func stop(_ arguments: [String: Any], now: Date) -> [String: Any] {
        for index in selectedIndices(arguments, now: now) {
            torrents[index].status = .stopped
            torrents[index].rateDownload = 0
            torrents[index].rateUpload = 0
            torrents[index].peersConnected = 0
            torrents[index].peersSendingToUs = 0
            torrents[index].peersGettingFromUs = 0
            torrents[index].lastChange = now
        }
        processQueues()
        return [:]
    }

    private func verify(_ arguments: [String: Any], now: Date) -> [String: Any] {
        for index in selectedIndices(arguments, now: now) where torrents[index].status != .check {
            let wasRunning = torrents[index].status != .stopped
            torrents[index].statusAfterCheck = wasRunning ? (torrents[index].isComplete ? .seed : .download) : .stopped
            torrents[index].status = .checkWait
            torrents[index].recheckProgress = 0
            torrents[index].rateDownload = 0
            torrents[index].rateUpload = 0
            torrents[index].lastChange = now
        }
        return [:]
    }

    private func touch(_ arguments: [String: Any], now: Date) -> [String: Any] {
        for index in selectedIndices(arguments, now: now) { torrents[index].lastChange = now }
        return [:]
    }

    private func torrentSetLocation(_ arguments: [String: Any], now: Date) -> (String, [String: Any]) {
        guard let location = arguments["location"] as? String, !location.isEmpty else {
            return ("no location specified", [:])
        }
        for index in selectedIndices(arguments, now: now) {
            torrents[index].downloadDir = location
            torrents[index].lastChange = now
        }
        return ("success", [:])
    }

    private func torrentRenamePath(_ arguments: [String: Any], now: Date) -> (String, [String: Any]) {
        let indices = selectedIndices(arguments, now: now)
        guard indices.count == 1, let path = arguments["path"] as? String, let newName = arguments["name"] as? String,
              !newName.isEmpty, !newName.contains("/")
        else { return ("Invalid argument", [:]) }
        let index = indices[0]
        var torrent = torrents[index]
        let parent = (path as NSString).deletingLastPathComponent
        let newPath = parent.isEmpty ? newName : parent + "/" + newName
        var found = false
        for fileIndex in torrent.files.indices {
            let name = torrent.files[fileIndex].name
            if name == path {
                torrent.files[fileIndex].name = newPath
                found = true
            } else if name.hasPrefix(path + "/") {
                torrent.files[fileIndex].name = newPath + name.dropFirst(path.count)
                found = true
            }
        }
        guard found else { return ("Invalid argument", [:]) }
        if path == torrent.name { torrent.name = newName }
        torrent.lastChange = now
        torrents[index] = torrent
        return ("success", ["id": torrent.id, "path": path, "name": newName])
    }

    private func queueMove(_ method: String, _ arguments: [String: Any], now: Date) -> [String: Any] {
        let selected = Set(selectedIndices(arguments, now: now).map { torrents[$0].id })
        var order = torrents.sorted { $0.queuePosition < $1.queuePosition }.map(\.id)
        switch method {
        case "queue-move-top":
            order = order.filter(selected.contains) + order.filter { !selected.contains($0) }
        case "queue-move-bottom":
            order = order.filter { !selected.contains($0) } + order.filter(selected.contains)
        case "queue-move-up":
            for i in order.indices.dropFirst() where selected.contains(order[i]) && !selected.contains(order[i - 1]) {
                order.swapAt(i, i - 1)
            }
        default:
            for i in order.indices.dropLast().reversed() where selected.contains(order[i]) && !selected.contains(order[i + 1]) {
                order.swapAt(i, i + 1)
            }
        }
        for (position, id) in order.enumerated() {
            if let index = torrents.firstIndex(where: { $0.id == id }), torrents[index].queuePosition != position {
                torrents[index].queuePosition = position
                torrents[index].lastChange = now
            }
        }
        return [:]
    }

    /// Makes queue positions contiguous after removals and explicit position changes.
    private func normalizeQueue() {
        let order = torrents.indices.sorted { (torrents[$0].queuePosition, torrents[$0].id) < (torrents[$1].queuePosition, torrents[$1].id) }
        for (position, index) in order.enumerated() { torrents[index].queuePosition = position }
    }

    // MARK: - Session methods

    private func sessionGet(_ arguments: [String: Any]) -> [String: Any] {
        var values = settings
        values["session-id"] = currentSessionID
        if let fields = arguments["fields"] as? [String], !fields.isEmpty {
            values = values.filter { fields.contains($0.key) }
        }
        return values
    }

    private func sessionSet(_ arguments: [String: Any]) -> (String, [String: Any]) {
        let readOnly: Set<String> = ["version", "rpc-version", "rpc-version-minimum", "rpc-version-semver", "config-dir", "blocklist-size", "session-id", "units"]
        for (key, value) in arguments where !readOnly.contains(key) && settings[key] != nil {
            settings[key] = value
        }
        processQueues()
        return ("success", [:])
    }

    private func sessionStats(now: Date) -> [String: Any] {
        let active = torrents.filter { $0.rateDownload > 0 || $0.rateUpload > 0 }.count
        let paused = torrents.filter { $0.status == .stopped }.count
        let uptime = Int(now.timeIntervalSince(startDate))
        return [
            "activeTorrentCount": active,
            "pausedTorrentCount": paused,
            "torrentCount": torrents.count,
            "downloadSpeed": torrents.reduce(Int64(0)) { $0 + $1.rateDownload },
            "uploadSpeed": torrents.reduce(Int64(0)) { $0 + $1.rateUpload },
            "current-stats": [
                "uploadedBytes": sessionUploaded, "downloadedBytes": sessionDownloaded,
                "filesAdded": filesAdded, "sessionCount": 1, "secondsActive": uptime,
            ],
            "cumulative-stats": [
                "uploadedBytes": cumulativeUploaded, "downloadedBytes": cumulativeDownloaded,
                "filesAdded": 1_234 + filesAdded, "sessionCount": 57, "secondsActive": 31_536_000 + uptime,
            ],
        ]
    }

    private func freeSpace(_ arguments: [String: Any]) -> (String, [String: Any]) {
        guard let path = arguments["path"] as? String, path.hasPrefix("/") else {
            return ("directory path is not absolute", [:])
        }
        let total: Int64 = 4_000_000_000_000
        let used = torrents.reduce(Int64(0)) { $0 + $1.have } + 1_700_000_000_000
        return ("success", ["path": path, "size-bytes": max(0, total - used), "total_size": total])
    }

    // MARK: - Simulation

    private func speedLimit(_ direction: String) -> Int64? {
        if settings["alt-speed-enabled"] as? Bool == true {
            return Int64(settings["alt-speed-\(direction)"] as? Int ?? 50) * 1000
        }
        if settings["speed-limit-\(direction)-enabled"] as? Bool == true {
            return Int64(settings["speed-limit-\(direction)"] as? Int ?? 100) * 1000
        }
        return nil
    }

    /// Starts queued torrents while slots are free.
    private func processQueues() {
        let downloadLimit = settings["download-queue-enabled"] as? Bool == true ? settings["download-queue-size"] as? Int ?? 5 : Int.max
        let seedLimit = settings["seed-queue-enabled"] as? Bool == true ? settings["seed-queue-size"] as? Int ?? 10 : Int.max
        var downloading = torrents.filter { $0.status == .download }.count
        var seeding = torrents.filter { $0.status == .seed }.count
        for index in torrents.indices.sorted(by: { torrents[$0].queuePosition < torrents[$1].queuePosition }) {
            switch torrents[index].status {
            case .downloadWait where downloading < downloadLimit:
                torrents[index].status = .download
                torrents[index].lastChange = lastTick
                downloading += 1
            case .seedWait where seeding < seedLimit:
                torrents[index].status = .seed
                torrents[index].lastChange = lastTick
                seeding += 1
            default:
                break
            }
        }
    }

    private func advance(to now: Date) {
        let dt = min(now.timeIntervalSince(lastTick), 60)
        guard dt > 0 else { return }
        lastTick = now
        let nowSeconds = Int(now.timeIntervalSince1970)
        processQueues()

        // First pass: state transitions and desired rates.
        for index in torrents.indices {
            var t = torrents[index]
            switch t.status {
            case .checkWait:
                t.status = .check
                t.lastChange = now
            case .check:
                t.recheckProgress = min(1, t.recheckProgress + dt * 0.1)
                if t.recheckProgress >= 1 {
                    t.recheckProgress = 0
                    t.status = t.statusAfterCheck == .download && t.isComplete ? .seed : t.statusAfterCheck
                }
                t.lastChange = now
            case .download:
                if t.metadataPercentComplete < 1 {
                    t.metadataPercentComplete = min(1, t.metadataPercentComplete + dt * 0.2)
                    t.rateDownload = 0
                } else {
                    t.rateDownload = t.baseDownloadRate == 0 ? 0 : Int64(Double(t.baseDownloadRate) * Double.random(in: 0.5...1.5))
                }
                t.rateUpload = Int64(Double(t.baseUploadRate) * Double.random(in: 0...0.6))
                t.peersSendingToUs = t.rateDownload > 0 ? Int.random(in: 3...40) : 0
                t.peersGettingFromUs = t.rateUpload > 0 ? Int.random(in: 0...8) : 0
                t.peersConnected = t.peersSendingToUs + t.peersGettingFromUs + Int.random(in: 0...10)
                t.lastChange = now
            case .seed:
                t.rateDownload = 0
                t.rateUpload = Bool.random() ? Int64(Double(t.baseUploadRate) * Double.random(in: 0.2...1.5)) : 0
                t.peersSendingToUs = 0
                t.peersGettingFromUs = t.rateUpload > 0 ? Int.random(in: 1...12) : 0
                t.peersConnected = t.peersGettingFromUs + Int.random(in: 0...6)
                t.lastChange = now
            case .stopped, .downloadWait, .seedWait:
                if t.rateDownload != 0 || t.rateUpload != 0 || t.peersConnected != 0 {
                    t.rateDownload = 0
                    t.rateUpload = 0
                    t.peersConnected = 0
                    t.peersSendingToUs = 0
                    t.peersGettingFromUs = 0
                    t.lastChange = now
                }
            }
            torrents[index] = t
        }

        // Apply the global (or alternative) speed limits by scaling all rates.
        for (direction, keyPath) in [("down", \MockTorrent.rateDownload), ("up", \MockTorrent.rateUpload)] {
            guard let limit = speedLimit(direction) else { continue }
            let total = torrents.reduce(Int64(0)) { $0 + $1[keyPath: keyPath] }
            guard total > limit, total > 0 else { continue }
            let factor = Double(limit) / Double(total)
            for index in torrents.indices {
                torrents[index][keyPath: keyPath] = Int64(Double(torrents[index][keyPath: keyPath]) * factor)
            }
        }

        // Second pass: transfer data.
        let ratioLimit = settings["seedRatioLimited"] as? Bool == true ? settings["seedRatioLimit"] as? Double : nil
        for index in torrents.indices {
            var t = torrents[index]
            let downloaded = min(Int64(Double(t.rateDownload) * dt), t.leftUntilDone)
            let uploaded = Int64(Double(t.rateUpload) * dt)
            t.have += downloaded
            t.downloadedEver += downloaded
            t.uploadedEver += uploaded
            sessionDownloaded += downloaded
            sessionUploaded += uploaded
            cumulativeDownloaded += downloaded
            cumulativeUploaded += uploaded
            if downloaded > 0 || uploaded > 0 { t.activityDate = nowSeconds }
            if t.status == .download {
                t.secondsDownloading += Int(dt)
                if t.isComplete {
                    t.status = .seed
                    t.doneDate = nowSeconds
                    t.rateDownload = 0
                }
            } else if t.status == .seed {
                t.secondsSeeding += Int(dt)
                if let ratioLimit, t.uploadRatio >= ratioLimit {
                    t.status = .stopped
                    t.rateUpload = 0
                    t.peersConnected = 0
                    t.peersGettingFromUs = 0
                }
            }
            torrents[index] = t
        }
    }

    // MARK: - Helpers

    /// Deterministic 40-hex-digit pseudo info-hash (FNV-1a with different offsets).
    static func fnvHash(_ data: Data) -> String {
        (0..<5).map { round in
            var hash: UInt64 = 0xcbf2_9ce4_8422_2325 &+ UInt64(round) &* 0x100_0000_01b3
            for byte in data {
                hash ^= UInt64(byte)
                hash = hash &* 0x100_0000_01b3
            }
            return String(format: "%08x", UInt32(truncatingIfNeeded: hash ^ (hash >> 32)))
        }.joined()
    }

    nonisolated(unsafe) static let defaultSettings: [String: Any] = [
        "alt-speed-down": 50, "alt-speed-enabled": false,
        "alt-speed-time-begin": 540, "alt-speed-time-day": 127, "alt-speed-time-enabled": false,
        "alt-speed-time-end": 1020, "alt-speed-up": 50,
        "blocklist-enabled": false, "blocklist-size": 0, "blocklist-url": "https://blocklist.example/list.gz",
        "cache-size-mb": 4, "config-dir": "/var/lib/transmission/.config/transmission-daemon",
        "dht-enabled": true, "download-dir": "/data/downloads",
        "download-queue-enabled": true, "download-queue-size": 5,
        "encryption": "preferred",
        "idle-seeding-limit": 30, "idle-seeding-limit-enabled": false,
        "incomplete-dir": "/data/incomplete", "incomplete-dir-enabled": false,
        "lpd-enabled": false,
        "peer-limit-global": 200, "peer-limit-per-torrent": 50, "peer-port": 51413,
        "peer-port-random-on-start": false, "pex-enabled": true, "port-forwarding-enabled": true,
        "queue-stalled-enabled": true, "queue-stalled-minutes": 30,
        "rename-partial-files": true,
        "rpc-version": MockDaemon.rpcVersion, "rpc-version-minimum": 14, "rpc-version-semver": "5.4.0",
        "script-torrent-done-enabled": false, "script-torrent-done-filename": "",
        "seed-queue-enabled": false, "seed-queue-size": 10,
        "seedRatioLimit": 2.0, "seedRatioLimited": false,
        "speed-limit-down": 10_000, "speed-limit-down-enabled": false,
        "speed-limit-up": 2_000, "speed-limit-up-enabled": false,
        "start-added-torrents": true, "trash-original-torrent-files": false,
        "utp-enabled": true, "version": "4.0.6 (mock)",
        "units": [
            "speed-units": ["kB/s", "MB/s", "GB/s", "TB/s"], "speed-bytes": 1000,
            "size-units": ["kB", "MB", "GB", "TB"], "size-bytes": 1000,
            "memory-units": ["KiB", "MiB", "GiB", "TiB"], "memory-bytes": 1024,
        ] as [String: Any],
    ]
}
