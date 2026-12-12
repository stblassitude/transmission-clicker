import Foundation

/// Simulated torrent inside ``MockDaemon``.
struct MockTorrent {
    enum Status: Int {
        case stopped = 0, checkWait, check, downloadWait, download, seedWait, seed
    }

    struct File {
        var name: String
        var length: Int64
        var wanted = true
        var priority = 0
    }

    var id: Int
    var hashString: String
    var name: String
    var files: [File]
    var pieceSize: Int64
    var status: Status
    /// Status to return to after verification finishes.
    var statusAfterCheck: Status = .stopped
    /// Bytes of wanted data present.
    var have: Int64
    var downloadedEver: Int64 = 0
    var uploadedEver: Int64 = 0
    var corruptEver: Int64 = 0
    var downloadDir: String
    var labels: [String]
    var trackers: [String]
    var addedDate: Int
    var doneDate = 0
    var activityDate = 0
    var startDate = 0
    var dateCreated: Int
    var comment: String
    var creator = "mktorrent 1.1"
    var isPrivate: Bool
    var error = 0
    var errorString = ""
    var queuePosition: Int
    var bandwidthPriority = 0
    var recheckProgress = 0.0
    var metadataPercentComplete = 1.0
    var secondsSeeding = 0
    var secondsDownloading = 0
    /// Nominal transfer speeds the simulation fluctuates around (bytes/s).
    var baseDownloadRate: Int64
    var baseUploadRate: Int64
    var rateDownload: Int64 = 0
    var rateUpload: Int64 = 0
    var peersConnected = 0
    var peersSendingToUs = 0
    var peersGettingFromUs = 0
    /// Remaining per-torrent settings that `torrent-set` may change and `torrent-get` returns.
    var settings: [String: Any] = [
        "downloadLimit": 100, "downloadLimited": false,
        "uploadLimit": 100, "uploadLimited": false,
        "honorsSessionLimits": true,
        "seedRatioLimit": 2.0, "seedRatioMode": 0,
        "seedIdleLimit": 30, "seedIdleMode": 0,
        "peer-limit": 50,
        "sequentialDownload": false,
    ]
    /// Time of the last change, for `recently-active` queries.
    var lastChange: Date = .distantPast

    var totalSize: Int64 { files.reduce(0) { $0 + $1.length } }
    var sizeWhenDone: Int64 { files.filter(\.wanted).reduce(0) { $0 + $1.length } }
    var leftUntilDone: Int64 { max(0, sizeWhenDone - have) }
    var percentDone: Double { sizeWhenDone == 0 ? 0 : Double(have) / Double(sizeWhenDone) }
    var pieceCount: Int { Int((totalSize + pieceSize - 1) / max(pieceSize, 1)) }
    var isComplete: Bool { metadataPercentComplete >= 1 && leftUntilDone == 0 }

    var uploadRatio: Double {
        if downloadedEver == 0 { return uploadedEver > 0 ? -2 : (have > 0 ? Double(uploadedEver) / Double(have) : -1) }
        return Double(uploadedEver) / Double(downloadedEver)
    }

    var eta: Int {
        switch status {
        case .download:
            return rateDownload > 0 ? Int(leftUntilDone / rateDownload) : -2
        default:
            return -1
        }
    }

    var magnetLink: String {
        var link = "magnet:?xt=urn:btih:\(hashString)&dn=\(name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? name)"
        for tracker in trackers {
            link += "&tr=\(tracker.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? tracker)"
        }
        return link
    }

    /// Bytes present per file, filling files in order.
    func fileBytesCompleted() -> [Int64] {
        var remaining = have
        return files.map { file in
            guard file.wanted else { return 0 }
            let done = min(file.length, remaining)
            remaining -= done
            return done
        }
    }

    /// Base64 bitfield of the pieces present, spread evenly over the torrent.
    func piecesBitfield() -> String {
        let count = pieceCount
        guard count > 0 else { return "" }
        let haveCount = Int(Double(count) * min(1, Double(have) / Double(max(totalSize, 1))))
        var bytes = [UInt8](repeating: 0, count: (count + 7) / 8)
        for piece in 0..<count where haveCount > 0 && (piece * haveCount / count) != ((piece + 1) * haveCount / count) {
            bytes[piece / 8] |= 0x80 >> UInt8(piece % 8)
        }
        return Data(bytes).base64EncodedString()
    }

    /// Value for one `torrent-get` field, or `nil` for unknown fields.
    func value(for field: String, now: Date) -> Any? {
        // Until a magnet link's metadata has arrived, sizes and files are unknown.
        if metadataPercentComplete < 1 {
            switch field {
            case "totalSize", "sizeWhenDone", "leftUntilDone", "pieceCount", "percentDone", "percentComplete", "desiredAvailable":
                return 0
            case "files", "fileStats", "wanted", "priorities":
                return [Any]()
            default:
                break
            }
        }
        return switch field {
        case "id": id
        case "hashString": hashString
        case "name": name
        case "status": status.rawValue
        case "error": error
        case "errorString": errorString
        case "totalSize": totalSize
        case "sizeWhenDone": sizeWhenDone
        case "leftUntilDone": leftUntilDone
        case "haveValid": have
        case "haveUnchecked": 0
        case "desiredAvailable": leftUntilDone
        case "downloadedEver": downloadedEver
        case "uploadedEver": uploadedEver
        case "corruptEver": corruptEver
        case "percentDone": percentDone
        case "percentComplete": totalSize == 0 ? 0 : Double(have) / Double(totalSize)
        case "recheckProgress": recheckProgress
        case "metadataPercentComplete": metadataPercentComplete
        case "uploadRatio": uploadRatio
        case "rateDownload": rateDownload
        case "rateUpload": rateUpload
        case "eta": eta
        case "etaIdle": -1
        case "peersConnected": peersConnected
        case "peersSendingToUs": peersSendingToUs
        case "peersGettingFromUs": peersGettingFromUs
        case "webseedsSendingToUs": 0
        case "maxConnectedPeers", "peer-limit": settings["peer-limit"]
        case "downloadDir": downloadDir
        case "addedDate": addedDate
        case "doneDate": doneDate
        case "activityDate": activityDate
        case "startDate": startDate
        case "dateCreated": dateCreated
        case "secondsSeeding": secondsSeeding
        case "secondsDownloading": secondsDownloading
        case "queuePosition": queuePosition
        case "bandwidthPriority": bandwidthPriority
        case "isFinished": status == .stopped && isComplete
        case "isStalled": status == .download && rateDownload == 0
        case "isPrivate": isPrivate
        case "labels": labels
        case "comment": comment
        case "creator": creator
        case "magnetLink": magnetLink
        case "pieceCount": pieceCount
        case "pieceSize": pieceSize
        case "pieces": piecesBitfield()
        case "trackers":
            trackers.enumerated().map { index, announce in
                ["id": index, "announce": announce, "scrape": announce.replacingOccurrences(of: "announce", with: "scrape"), "tier": index, "sitename": URLComponents(string: announce)?.host ?? ""] as [String: Any]
            }
        case "trackerList":
            trackers.joined(separator: "\n\n")
        case "trackerStats":
            trackers.enumerated().map { index, announce in trackerStat(index: index, announce: announce, now: now) }
        case "files":
            zip(files, fileBytesCompleted()).map { file, done in
                ["name": file.name, "length": file.length, "bytesCompleted": done] as [String: Any]
            }
        case "fileStats":
            zip(files, fileBytesCompleted()).map { file, done in
                ["bytesCompleted": done, "wanted": file.wanted, "priority": file.priority] as [String: Any]
            }
        case "wanted": files.map { $0.wanted ? 1 : 0 }
        case "priorities": files.map(\.priority)
        case "peers": peers(now: now)
        case "webseeds": [String]()
        case "file-count": files.count
        default: settings[field]
        }
    }

    private func trackerStat(index: Int, announce: String, now: Date) -> [String: Any] {
        let host = URLComponents(string: announce)?.host ?? announce
        let failing = error == 2 && index == 0
        let seeders = Int(hashString.prefix(2), radix: 16).map { $0 % 200 } ?? 10
        return [
            "id": index, "tier": index, "announce": announce, "host": host, "sitename": host,
            "scrape": announce.replacingOccurrences(of: "announce", with: "scrape"),
            "announceState": status == .stopped ? 0 : 1,
            "hasAnnounced": status != .stopped, "lastAnnounceSucceeded": !failing,
            "lastAnnounceResult": failing ? errorString : "Success",
            "lastAnnounceTime": Int(now.timeIntervalSince1970) - 600,
            "nextAnnounceTime": status == .stopped ? 0 : Int(now.timeIntervalSince1970) + 1200,
            "lastAnnouncePeerCount": failing ? 0 : 50,
            "seederCount": failing ? -1 : seeders, "leecherCount": failing ? -1 : seeders / 3 + 1,
            "downloadCount": failing ? -1 : seeders * 7,
            "isBackup": false, "hasScraped": true, "lastScrapeSucceeded": !failing,
        ]
    }

    /// Generates a peer list consistent with the current counters.
    private func peers(now: Date) -> [[String: Any]] {
        var random = SeededRandom(seed: UInt64(id) &* 7919 &+ UInt64(now.timeIntervalSince1970 / 30))
        let clients = ["Transmission 4.0.6", "qBittorrent 5.1.2", "Deluge 2.2.0", "libtorrent (Rasterbar) 2.0.11", "µTorrent 3.6.0", "BiglyBT 3.8.0.2"]
        return (0..<peersConnected).map { index in
            let sending = index < peersSendingToUs
            let getting = index >= peersConnected - peersGettingFromUs
            let address = "\(Int.random(in: 11...223, using: &random)).\(Int.random(in: 0...255, using: &random)).\(Int.random(in: 0...255, using: &random)).\(Int.random(in: 1...254, using: &random))"
            return [
                "address": address,
                "port": Int.random(in: 1025...65000, using: &random),
                "clientName": clients[Int.random(in: 0..<clients.count, using: &random)],
                "progress": sending ? 1.0 : Double(Int.random(in: 0...100, using: &random)) / 100,
                "rateToClient": sending && peersSendingToUs > 0 ? rateDownload / Int64(peersSendingToUs) : 0,
                "rateToPeer": getting && peersGettingFromUs > 0 ? rateUpload / Int64(peersGettingFromUs) : 0,
                "flagStr": sending ? "DEX" : (getting ? "UEI" : "?E"),
                "isEncrypted": true, "isIncoming": Bool.random(using: &random), "isUTP": Bool.random(using: &random),
                "isDownloadingFrom": sending, "isUploadingTo": getting,
                "clientIsChoked": !getting, "clientIsInterested": sending,
                "peerIsChoked": !sending, "peerIsInterested": getting,
            ] as [String: Any]
        }
    }
}

// MARK: - Sample data

extension MockTorrent {
    static func hash(_ seed: UInt64) -> String {
        var random = SeededRandom(seed: seed)
        return (0..<5).map { _ in String(format: "%08x", UInt32(truncatingIfNeeded: random.next())) }.joined()
    }

    /// About 30 varied torrents across several folders, trackers, labels and states.
    static func samples(now: Date) -> [MockTorrent] {
        let mb: Int64 = 1_000_000
        let gb: Int64 = 1_000_000_000
        let trackers = [
            "https://tracker.distro.example/announce",
            "udp://open.tracker.example:1337/announce",
            "udp://tracker.archive.example:6969/announce",
            "https://private.tracker.example/a/0123456789abcdef/announce",
            "http://films.tracker.example:8080/announce",
        ]

        // name, files, folder, trackers, labels, initial state, progress, private
        typealias Spec = (name: String, files: [(String, Int64)], dir: String, trackers: [Int], labels: [String], status: Status, progress: Double, isPrivate: Bool)
        let specs: [Spec] = [
            ("ubuntu-26.04-desktop-amd64.iso", [("ubuntu-26.04-desktop-amd64.iso", 6_300 * mb)], "/data/downloads/iso", [0, 1], ["linux"], .seed, 1, false),
            ("debian-13.2.0-amd64-netinst.iso", [("debian-13.2.0-amd64-netinst.iso", 754 * mb)], "/data/downloads/iso", [0], ["linux"], .seed, 1, false),
            ("Fedora-Workstation-Live-43.iso", [("Fedora-Workstation-Live-43.iso", 2_400 * mb)], "/data/downloads/iso", [0, 1], ["linux"], .download, 0.42, false),
            ("archlinux-2026.12.01-x86_64.iso", [("archlinux-2026.12.01-x86_64.iso", 1_250 * mb)], "/data/downloads/iso", [0], ["linux"], .download, 0.08, false),
            ("FreeBSD-15.0-RELEASE-amd64-dvd1.iso", [("FreeBSD-15.0-RELEASE-amd64-dvd1.iso", 4_700 * mb)], "/data/downloads/iso", [0], ["bsd"], .stopped, 0.65, false),
            ("Linux Mint 23 Cinnamon", [("linuxmint-23-cinnamon-64bit.iso", 2_900 * mb), ("sha256sum.txt", 1_024), ("sha256sum.txt.gpg", 833)], "/data/downloads/iso", [0, 1], ["linux"], .seed, 1, false),
            ("NixOS 26.05 minimal", [("nixos-minimal-26.05-x86_64-linux.iso", 1_100 * mb)], "/data/downloads/iso", [1], ["linux"], .downloadWait, 0, false),
            ("kali-linux-2026.4-installer-amd64.iso", [("kali-linux-2026.4-installer-amd64.iso", 4_100 * mb)], "/data/downloads/iso", [1], ["linux", "security"], .download, 0.91, false),
            ("Raspberry Pi OS (64-bit) 2026-11", [("2026-11-19-raspios-trixie-arm64.img.xz", 1_200 * mb)], "/data/downloads/iso", [1], ["linux", "arm"], .seed, 1, false),
            ("Tails 7.3", [("tails-amd64-7.3.img", 1_500 * mb), ("tails-amd64-7.3.img.sig", 833)], "/data/downloads/iso", [0], ["linux", "security"], .stopped, 1, false),
            ("Big Buck Bunny (2008) [1080p]", [("Big Buck Bunny.mp4", 355 * mb), ("poster.jpg", 310_000), ("Big Buck Bunny.srt", 12_000)], "/data/media/movies", [4], ["movies", "open-movie"], .seed, 1, false),
            ("Sintel (2010) [4K]", [("Sintel.4k.mkv", 3_900 * mb), ("Subs/Sintel.en.srt", 9_000), ("Subs/Sintel.de.srt", 9_400), ("Subs/Sintel.fr.srt", 9_300)], "/data/media/movies", [4], ["movies", "open-movie"], .download, 0.27, false),
            ("Tears of Steel (2012)", [("Tears of Steel.mkv", 2_400 * mb), ("Tears of Steel.en.srt", 15_000)], "/data/media/movies", [4], ["movies", "open-movie"], .seedWait, 1, false),
            ("Cosmos Laundromat (2015)", [("Cosmos Laundromat.mp4", 820 * mb)], "/data/media/movies", [4], ["movies", "open-movie"], .stopped, 0.13, false),
            ("Spring (2019)", [("Spring.mkv", 1_300 * mb)], "/data/media/movies", [4, 1], ["movies", "open-movie"], .check, 0.55, false),
            ("Elephants Dream (2006)", [("Elephants Dream.avi", 650 * mb)], "/data/media/movies", [4], ["movies", "open-movie"], .seed, 1, false),
            ("Blender Open Movie Collection", (1...12).map { ("Movie \($0).mkv", Int64(400 + $0 * 70) * mb) }, "/data/media/movies", [4, 1], ["movies"], .download, 0.61, false),
            ("Prelinger Archives - Duck and Cover (1951)", [("Duck and Cover.mp4", 120 * mb), ("Duck and Cover.ogv", 95 * mb)], "/data/archive", [2], ["archive"], .seed, 1, false),
            ("Project Gutenberg - Top 100 (EPUB)", (1...100).map { ("Books/book-\($0).epub", Int64(200_000 + $0 * 9_000)) }, "/data/archive", [2], ["books", "archive"], .seed, 1, false),
            ("enwiki-20261201-pages-articles-multistream.xml.bz2", [("enwiki-20261201-pages-articles-multistream.xml.bz2", 23 * gb)], "/data/archive", [2], ["archive", "data"], .download, 0.19, false),
            ("planet-261130.osm.pbf", [("planet-261130.osm.pbf", 82 * gb)], "/data/archive", [2], ["data", "maps"], .downloadWait, 0.02, false),
            ("Internet Archive - Grateful Dead 1977-05-08", (1...24).map { ("gd77-05-08 d\($0 / 10 + 1)t\(String(format: "%02d", $0)).flac", Int64(25 + $0 * 2) * mb) }, "/data/media/music", [2], ["music", "archive"], .seed, 1, false),
            ("Jamendo Selection - Ambient 2026", (1...15).map { ("Track \(String(format: "%02d", $0)).ogg", Int64(6 + $0) * mb) }, "/data/media/music", [1], ["music"], .stopped, 1, false),
            ("LibreOffice 26.2 Source", [("libreoffice-26.2.0.3.tar.xz", 280 * mb), ("libreoffice-dictionaries-26.2.0.3.tar.xz", 52 * mb), ("libreoffice-help-26.2.0.3.tar.xz", 140 * mb)], "/data/downloads", [0], ["source"], .seed, 1, false),
            ("Private Release Collection 2026", [("release.mkv", 8_200 * mb), ("release.nfo", 4_000)], "/data/downloads", [3], ["private"], .download, 0.73, true),
            ("Private Linux Archive", [("archive.tar", 12 * gb)], "/data/downloads", [3], ["private", "linux"], .seed, 1, true),
            ("Abandoned Upload [dead]", [("dead.bin", 3 * gb)], "/data/downloads", [1], [], .download, 0.33, false),
            ("Broken Tracker Example", [("example.zip", 450 * mb)], "/data/downloads", [0], [], .download, 0.05, false),
            ("Common Crawl Sample 2026-48", [("CC-MAIN-2026-48-sample.warc.gz", 5 * gb)], "/data/archive", [2], ["data"], .stopped, 0, false),
            ("GIMP 3.2.0 Installers", [("gimp-3.2.0-setup.exe", 340 * mb), ("gimp-3.2.0-arm64.dmg", 290 * mb), ("gimp-3.2.0-x86_64.AppImage", 220 * mb)], "/data/downloads", [0], ["software"], .seed, 1, false),
        ]

        var random = SeededRandom(seed: 42)
        let nowSeconds = Int(now.timeIntervalSince1970)
        return specs.enumerated().map { index, spec in
            let files = spec.files.map { File(name: spec.files.count > 1 ? "\(spec.name)/\($0.0)" : $0.0, length: $0.1) }
            let total = files.reduce(0) { $0 + $1.length }
            let have = Int64(Double(total) * spec.progress)
            let added = nowSeconds - Int.random(in: 3_600...(400 * 86_400), using: &random)
            var torrent = MockTorrent(
                id: index + 1,
                hashString: hash(UInt64(index) &+ 1000),
                name: spec.name,
                files: files,
                pieceSize: total > 4 * gb ? 4 * mb : (total > 500 * mb ? 1 * mb : 256_000),
                status: spec.status,
                have: have,
                downloadedEver: have + Int64(Double(have) * Double.random(in: 0...0.02, using: &random)),
                downloadDir: spec.dir,
                labels: spec.labels,
                trackers: spec.trackers.map { trackers[$0] },
                addedDate: added,
                dateCreated: added - Int.random(in: 0...(30 * 86_400), using: &random),
                comment: spec.isPrivate ? "Private torrent, do not share" : "Mock torrent generated for testing",
                isPrivate: spec.isPrivate,
                queuePosition: index,
                baseDownloadRate: Int64.random(in: 200_000...6_000_000, using: &random),
                baseUploadRate: Int64.random(in: 20_000...900_000, using: &random)
            )
            torrent.activityDate = nowSeconds - Int.random(in: 0...86_400, using: &random)
            torrent.startDate = added
            if have >= total {
                torrent.doneDate = added + Int.random(in: 600...86_400, using: &random)
                torrent.secondsSeeding = nowSeconds - torrent.doneDate
                torrent.uploadedEver = Int64(Double(total) * Double.random(in: 0...4, using: &random))
            }
            if spec.status == .check {
                torrent.statusAfterCheck = .download
                torrent.recheckProgress = 0.3
            }
            if spec.name.hasPrefix("Abandoned") {
                torrent.baseDownloadRate = 0
            }
            if spec.name.hasPrefix("Broken Tracker") {
                torrent.error = 2
                torrent.errorString = "Tracker gave HTTP response code 404 (Not Found)"
            }
            if spec.name.hasPrefix("Private Release") {
                torrent.files[0].priority = 1
                torrent.files[1].wanted = true
            }
            if spec.name.hasPrefix("Blender") {
                // A few unwanted files to exercise sizeWhenDone < totalSize.
                torrent.files[10].wanted = false
                torrent.files[11].wanted = false
                torrent.have = min(torrent.have, torrent.sizeWhenDone)
            }
            return torrent
        }
    }
}
