import Foundation

/// The status filters of transgui's filter pane.
public enum StatusFilter: String, CaseIterable, Identifiable, Sendable, Hashable {
    case all, downloading, completed, active, inactive, stopped, error, waiting

    public var id: Self { self }

    public func matches(_ torrent: Torrent) -> Bool {
        switch self {
        case .all: true
        case .downloading: torrent.status == .download
        case .completed: torrent.isComplete
        case .active: torrent.isActive
        case .inactive: !torrent.isActive && torrent.status != .stopped
        case .stopped: torrent.status == .stopped
        case .error: torrent.hasError
        case .waiting: torrent.status.isWaiting || torrent.status == .check
        }
    }
}

/// One entry of the sidebar.
public enum SidebarFilter: Hashable, Sendable {
    case status(StatusFilter)
    case label(String)
    case folder(String)
    case tracker(String)

    public func matches(_ torrent: Torrent) -> Bool {
        switch self {
        case .status(let filter): filter.matches(torrent)
        case .label(let label): torrent.labels.contains(label)
        case .folder(let folder): torrent.normalizedDownloadDir == folder
        case .tracker(let host): torrent.trackerHosts.contains(host)
        }
    }
}

/// Number of torrents per sidebar entry.
public struct FilterCounts: Sendable, Equatable {
    public var status: [StatusFilter: Int] = [:]
    /// Sorted by name.
    public var labels: [(name: String, count: Int)] = []
    /// Sorted by path.
    public var folders: [(path: String, count: Int)] = []
    /// Sorted by host.
    public var trackers: [(host: String, count: Int)] = []

    public init(torrents: some Collection<Torrent>) {
        var labelCounts: [String: Int] = [:]
        var folderCounts: [String: Int] = [:]
        var trackerCounts: [String: Int] = [:]
        for torrent in torrents {
            for filter in StatusFilter.allCases where filter.matches(torrent) {
                status[filter, default: 0] += 1
            }
            for label in Set(torrent.labels) { labelCounts[label, default: 0] += 1 }
            folderCounts[torrent.normalizedDownloadDir, default: 0] += 1
            for host in torrent.trackerHosts { trackerCounts[host, default: 0] += 1 }
        }
        labels = labelCounts.sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
            .map { (name: $0.key, count: $0.value) }
        folders = folderCounts.sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
            .map { (path: $0.key, count: $0.value) }
        trackers = trackerCounts.sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
            .map { (host: $0.key, count: $0.value) }
    }

    public static func == (lhs: FilterCounts, rhs: FilterCounts) -> Bool {
        lhs.status == rhs.status
            && lhs.labels.elementsEqual(rhs.labels, by: ==)
            && lhs.folders.elementsEqual(rhs.folders, by: ==)
            && lhs.trackers.elementsEqual(rhs.trackers, by: ==)
    }
}

extension Collection<Torrent> {
    /// Applies a sidebar filter and a name search.
    public func filtered(by filter: SidebarFilter?, search: String) -> [Torrent] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return self.filter { torrent in
            (filter?.matches(torrent) ?? true)
                && (query.isEmpty || torrent.name.localizedStandardContains(query))
        }
    }
}
