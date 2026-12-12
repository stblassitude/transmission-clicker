import Foundation
import Observation

/// Keeps the detail fields of one torrent current while a detail view is visible.
@MainActor
@Observable
public final class TorrentDetailModel {
    public let torrentID: Int
    public let store: TorrentStore
    public private(set) var details: TorrentDetails?
    public private(set) var loadError: String?
    /// Error from the last user action, for display in an alert.
    public var actionError: String?

    private var client: TransmissionClient { store.client }

    public init(torrentID: Int, store: TorrentStore) {
        self.torrentID = torrentID
        self.store = store
    }

    /// Refreshes until the calling task is cancelled (use from `.task`).
    public func run() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: store.refreshInterval)
        }
    }

    public func refresh() async {
        do {
            let fresh = try await client.torrentDetails(id: torrentID)
            if fresh != details { details = fresh }
            loadError = fresh == nil ? "The torrent no longer exists." : nil
        } catch is CancellationError {
        } catch {
            loadError = error.localizedDescription
        }
    }

    // MARK: - Files

    public func setWanted(_ wanted: Bool, files: [Int]) async {
        guard !files.isEmpty else { return }
        var update = TorrentSettingsUpdate()
        if wanted { update.filesWanted = files } else { update.filesUnwanted = files }
        await apply(update)
    }

    public func setPriority(_ priority: Priority, files: [Int]) async {
        guard !files.isEmpty else { return }
        var update = TorrentSettingsUpdate()
        switch priority {
        case .high: update.priorityHigh = files
        case .normal: update.priorityNormal = files
        case .low: update.priorityLow = files
        }
        await apply(update)
    }

    /// Renames a file or folder (the last path component of `path`).
    public func rename(path: String, to newName: String) async {
        do {
            _ = try await client.renamePath(id: torrentID, path: path, name: newName)
            await refresh()
            try? await store.refresh()
        } catch {
            actionError = error.localizedDescription
        }
    }

    // MARK: - Trackers

    /// Whether the daemon supports replacing the whole tracker list (rpc-version 17+).
    private var supportsTrackerList: Bool { (store.session?.rpcVersion ?? 0) >= 17 }

    public func addTrackers(_ urls: [String]) async {
        let urls = urls.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !urls.isEmpty, let details else { return }
        var update = TorrentSettingsUpdate()
        if supportsTrackerList {
            // New trackers get their own tiers, after the existing ones.
            update.trackerList = ([details.trackerList] + urls).filter { !$0.isEmpty }.joined(separator: "\n\n")
        } else {
            update.trackerAdd = urls
        }
        await apply(update)
    }

    public func removeTrackers(ids: Set<Int>) async {
        guard !ids.isEmpty, let details else { return }
        var update = TorrentSettingsUpdate()
        if supportsTrackerList {
            var copy = details
            copy.trackers.removeAll { ids.contains($0.id) }
            update.trackerList = copy.trackerList
        } else {
            update.trackerRemove = ids.sorted()
        }
        await apply(update)
    }

    public func replaceTracker(id: Int, with url: String) async {
        let url = url.trimmingCharacters(in: .whitespaces)
        guard !url.isEmpty, let details else { return }
        var update = TorrentSettingsUpdate()
        if supportsTrackerList {
            var copy = details
            if let index = copy.trackers.firstIndex(where: { $0.id == id }) { copy.trackers[index].announce = url }
            update.trackerList = copy.trackerList
        } else {
            update.trackerReplace = [(id, url)]
        }
        await apply(update)
    }

    // MARK: - Settings

    public func apply(_ update: TorrentSettingsUpdate) async {
        do {
            try await client.torrentSet(ids: .single(torrentID), update)
            await refresh()
            try? await store.refresh()
        } catch {
            actionError = error.localizedDescription
        }
    }
}
