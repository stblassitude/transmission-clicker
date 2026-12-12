import SwiftUI
import TransmissionKit

/// Formatting shared by list, detail and status bar.
enum Format {
    static func bytes(_ value: Int64) -> String {
        value.formatted(.byteCount(style: .file, spellsOutZero: false))
    }

    /// Transfer rate, or an en dash when idle.
    static func speed(_ bytesPerSecond: Int64) -> String {
        bytesPerSecond > 0 ? "\(bytes(bytesPerSecond))/s" : "–"
    }

    static func eta(_ seconds: Int) -> String {
        switch seconds {
        case -2: "∞"
        case ..<0: "–"
        default:
            Duration.seconds(seconds).formatted(
                .units(allowed: [.days, .hours, .minutes, .seconds], width: .narrow, maximumUnitCount: 2)
            )
        }
    }

    static func ratio(_ ratio: Double) -> String {
        switch ratio {
        case -2: "∞"
        case ..<0: "–"
        default: ratio.formatted(.number.precision(.fractionLength(2)))
        }
    }

    static func percent(_ fraction: Double) -> String {
        fraction.formatted(.percent.precision(.fractionLength(fraction > 0 && fraction < 1 ? 1 : 0)))
    }

    static func date(_ date: Date?) -> String {
        date?.formatted(date: .abbreviated, time: .shortened) ?? "–"
    }

    static func duration(_ seconds: Int) -> String {
        guard seconds > 0 else { return "–" }
        return Duration.seconds(seconds).formatted(.units(allowed: [.days, .hours, .minutes], width: .abbreviated, maximumUnitCount: 2))
    }
}

extension Torrent {
    var statusText: String {
        if error == .trackerError || error == .localError {
            return String(localized: "Error")
        }
        switch status {
        case .stopped: return isFinished ? String(localized: "Finished") : String(localized: "Stopped")
        case .checkWait: return String(localized: "Queued for verification")
        case .check: return String(localized: "Verifying \(Format.percent(recheckProgress))")
        case .downloadWait: return String(localized: "Queued")
        case .download:
            if isFetchingMetadata { return String(localized: "Retrieving metadata") }
            return isStalled ? String(localized: "Stalled") : String(localized: "Downloading")
        case .seedWait: return String(localized: "Queued for seeding")
        case .seed: return String(localized: "Seeding")
        }
    }

    var statusColor: Color {
        if error == .trackerError || error == .localError { return .red }
        switch status {
        case .download: return .blue
        case .seed: return .green
        case .check, .checkWait: return .orange
        case .downloadWait, .seedWait: return .secondary
        case .stopped: return .gray
        }
    }

    var statusSymbol: String {
        if error == .trackerError || error == .localError { return "exclamationmark.triangle.fill" }
        switch status {
        case .download: return "arrow.down.circle.fill"
        case .seed: return "arrow.up.circle.fill"
        case .check, .checkWait: return "arrow.triangle.2.circlepath.circle.fill"
        case .downloadWait, .seedWait: return "clock.fill"
        case .stopped: return isFinished || isComplete ? "checkmark.circle.fill" : "pause.circle.fill"
        }
    }

    /// Progress shown in bars: verification or metadata progress where applicable.
    var displayProgress: Double {
        if status == .check { return recheckProgress }
        if isFetchingMetadata { return metadataPercentComplete }
        return percentDone
    }

    /// One-line summary such as "1.2 GB of 4.7 GB (25.5%) – 3 min remaining".
    var progressSummary: String {
        if isFetchingMetadata {
            return String(localized: "Magnet link, metadata \(Format.percent(metadataPercentComplete))")
        }
        if isComplete {
            return String(localized: "\(Format.bytes(sizeWhenDone)), uploaded \(Format.bytes(uploadedEver)) (ratio \(Format.ratio(uploadRatio)))")
        }
        let have = sizeWhenDone - leftUntilDone
        var text = String(localized: "\(Format.bytes(have)) of \(Format.bytes(sizeWhenDone)) (\(Format.percent(percentDone)))")
        if status == .download, eta >= 0 {
            text += " – " + String(localized: "\(Format.eta(eta)) remaining")
        }
        return text
    }
}

extension StatusFilter {
    var title: String {
        switch self {
        case .all: String(localized: "All")
        case .downloading: String(localized: "Downloading")
        case .completed: String(localized: "Completed")
        case .active: String(localized: "Active")
        case .inactive: String(localized: "Inactive")
        case .stopped: String(localized: "Stopped")
        case .error: String(localized: "Error")
        case .waiting: String(localized: "Waiting")
        }
    }

    var symbol: String {
        switch self {
        case .all: "tray.full"
        case .downloading: "arrow.down.circle"
        case .completed: "checkmark.circle"
        case .active: "bolt.circle"
        case .inactive: "moon.zzz"
        case .stopped: "pause.circle"
        case .error: "exclamationmark.triangle"
        case .waiting: "clock"
        }
    }
}

extension SidebarFilter {
    var title: String {
        switch self {
        case .status(let filter): filter.title
        case .label(let label): label
        case .folder(let path): path.lastPathComponentForDisplay
        case .tracker(let host): host
        }
    }
}

extension String {
    /// Last path component, keeping "/" for the root.
    var lastPathComponentForDisplay: String {
        let component = (self as NSString).lastPathComponent
        return component.isEmpty ? self : component
    }
}

/// Sort options offered in the compact layout (the table sorts via its column headers).
enum TorrentSortKey: CaseIterable, Identifiable {
    case queue, name, size, progress, status, downloadSpeed, uploadSpeed, eta, ratio, added

    var id: Self { self }

    var title: String {
        switch self {
        case .queue: String(localized: "Queue Position")
        case .name: String(localized: "Name")
        case .size: String(localized: "Size")
        case .progress: String(localized: "Progress")
        case .status: String(localized: "Status")
        case .downloadSpeed: String(localized: "Download Speed")
        case .uploadSpeed: String(localized: "Upload Speed")
        case .eta: String(localized: "Time Remaining")
        case .ratio: String(localized: "Ratio")
        case .added: String(localized: "Date Added")
        }
    }

    func comparator(order: SortOrder = .forward) -> KeyPathComparator<Torrent> {
        switch self {
        case .queue: KeyPathComparator(\Torrent.queuePosition, order: order)
        case .name: KeyPathComparator(\Torrent.name, order: order)
        case .size: KeyPathComparator(\Torrent.sizeWhenDone, order: order)
        case .progress: KeyPathComparator(\Torrent.percentDone, order: order)
        case .status: KeyPathComparator(\Torrent.status, order: order)
        case .downloadSpeed: KeyPathComparator(\Torrent.rateDownload, order: order)
        case .uploadSpeed: KeyPathComparator(\Torrent.rateUpload, order: order)
        case .eta: KeyPathComparator(\Torrent.etaSortKey, order: order)
        case .ratio: KeyPathComparator(\Torrent.ratioSortKey, order: order)
        case .added: KeyPathComparator(\Torrent.addedSortKey, order: order)
        }
    }

    /// Default direction when the key is first chosen (largest/newest first for quantities).
    var defaultOrder: SortOrder {
        switch self {
        case .queue, .name, .status, .eta: .forward
        default: .reverse
        }
    }

    init?(comparator: KeyPathComparator<Torrent>?) {
        guard let comparator,
              let key = TorrentSortKey.allCases.first(where: { $0.comparator().keyPath == comparator.keyPath })
        else { return nil }
        self = key
    }
}
