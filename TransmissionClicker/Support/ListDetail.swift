import SwiftUI
import TransmissionKit

/// The detail "columns" shown below each torrent name in the regular-width list.
/// Their order is fixed; when space runs out, the last ones are dropped first.
enum ListDetail: String, CaseIterable, Identifiable {
    case progress, size, status, downloadSpeed, uploadSpeed, eta, ratio, peers, uploaded, added, completed, location, tracker, labels

    var id: Self { self }

    static let defaults: [ListDetail] = [.progress, .size, .status, .downloadSpeed, .uploadSpeed, .eta, .ratio, .peers, .added]

    var title: String {
        switch self {
        case .progress: String(localized: "Progress")
        case .size: String(localized: "Size")
        case .status: String(localized: "Status")
        case .downloadSpeed: String(localized: "Download Speed")
        case .uploadSpeed: String(localized: "Upload Speed")
        case .eta: String(localized: "Time Remaining")
        case .ratio: String(localized: "Ratio")
        case .peers: String(localized: "Seeds / Peers")
        case .uploaded: String(localized: "Uploaded")
        case .added: String(localized: "Date Added")
        case .completed: String(localized: "Date Completed")
        case .location: String(localized: "Location")
        case .tracker: String(localized: "Tracker")
        case .labels: String(localized: "Labels")
        }
    }

    var width: CGFloat {
        switch self {
        case .progress: 160
        case .size: 72
        case .status: 140
        case .downloadSpeed, .uploadSpeed: 92
        case .eta: 76
        case .ratio: 62
        case .peers: 74
        case .uploaded: 84
        case .added, .completed: 104
        case .location: 180
        case .tracker: 160
        case .labels: 140
        }
    }

    /// Stored as a comma-separated list in `@AppStorage`.
    static func decode(_ string: String) -> [ListDetail] {
        let set = Set(string.split(separator: ",").compactMap { ListDetail(rawValue: String($0)) })
        return allCases.filter(set.contains)
    }

    static func encode(_ details: [ListDetail]) -> String {
        details.map(\.rawValue).joined(separator: ",")
    }
}

extension Priority {
    var title: String {
        switch self {
        case .high: String(localized: "High")
        case .normal: String(localized: "Normal")
        case .low: String(localized: "Low")
        }
    }

    var symbol: String {
        switch self {
        case .high: "arrow.up.circle"
        case .normal: "equal.circle"
        case .low: "arrow.down.circle"
        }
    }
}

extension LimitMode {
    var title: String {
        switch self {
        case .global: String(localized: "Use Global Setting")
        case .single: String(localized: "Custom")
        case .unlimited: String(localized: "Unlimited")
        }
    }
}
