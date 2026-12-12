import Foundation
import Observation

/// Live state of one daemon connection, kept current by polling.
///
/// The first refresh fetches all torrents. Later refreshes ask only for `recently-active`
/// torrents (plus the ids removed since), with a periodic full refresh to stay consistent,
/// like transgui does.
@MainActor
@Observable
public final class TorrentStore {
    public enum ConnectionState: Equatable, Sendable {
        case idle
        case connecting
        case connected
        case failed(String)
    }

    public let client: TransmissionClient

    public private(set) var state: ConnectionState = .idle
    /// All torrents, ordered by queue position.
    public private(set) var torrents: [Torrent] = []
    public private(set) var session: Session?
    public private(set) var stats: SessionStats?
    public private(set) var freeSpace: FreeSpace?
    /// Error from the last user-initiated action, for display in an alert.
    public var actionError: String?

    public var refreshInterval: Duration

    /// Every n-th refresh fetches all torrents instead of only recently active ones.
    public var fullRefreshEvery = 30
    /// Every n-th refresh also fetches session settings and free space.
    public var sessionRefreshEvery = 10

    private var torrentsByID: [Int: Torrent] = [:]
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var refreshCount = 0
    @ObservationIgnored private var needsFullRefresh = true

    public init(client: TransmissionClient, refreshInterval: Duration = .seconds(3)) {
        self.client = client
        self.refreshInterval = refreshInterval
    }

    public func torrent(id: Int) -> Torrent? {
        torrentsByID[id]
    }

    public var isPolling: Bool { pollTask != nil }

    // MARK: - Polling

    public func startPolling() {
        guard pollTask == nil else { return }
        if state == .idle { state = .connecting }
        pollTask = Task { [weak self] in
            await self?.pollLoop()
        }
    }

    public func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    private func pollLoop() async {
        var consecutiveFailures = 0
        while !Task.isCancelled {
            do {
                try await refresh()
                consecutiveFailures = 0
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                consecutiveFailures += 1
                state = .failed(error.localizedDescription)
                needsFullRefresh = true
                if let error = error as? TransmissionError, error == .unauthorized || error == .forbidden {
                    // Retrying cannot help until the user changes the connection settings.
                    pollTask = nil
                    return
                }
            }
            // Back off while the server is unreachable, up to 30 seconds.
            let delay = consecutiveFailures == 0
                ? refreshInterval
                : min(refreshInterval * (1 << min(consecutiveFailures, 4)), .seconds(30))
            try? await Task.sleep(for: delay)
        }
    }

    /// Fetches torrents and statistics once. Also called by the polling loop.
    public func refresh() async throws {
        let refreshSession = session == nil || refreshCount % sessionRefreshEvery == 0
        if refreshSession {
            session = try await client.sessionGet()
        }
        async let statsResult = client.sessionStats()
        try await refreshTorrents()
        let newStats = try await statsResult
        if stats != newStats { stats = newStats }
        if refreshSession, let dir = session?.downloadDir, !dir.isEmpty {
            // Not all daemons allow free-space queries (e.g. restricted RPC users); ignore failures.
            freeSpace = try? await client.freeSpace(path: dir)
        }
        refreshCount += 1
        if state != .connected { state = .connected }
    }

    private func refreshTorrents() async throws {
        let full = needsFullRefresh || refreshCount % fullRefreshEvery == 0
        let response = try await client.torrentGet(fields: Torrent.listFields, ids: full ? nil : .recentlyActive)
        var byID: [Int: Torrent]
        if full {
            byID = Dictionary(response.torrents.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
            needsFullRefresh = false
        } else {
            byID = torrentsByID
            for torrent in response.torrents { byID[torrent.id] = torrent }
            for id in response.removed { byID[id] = nil }
        }
        // Assign once (and only on change) to keep observation updates to a minimum.
        if byID != torrentsByID { torrentsByID = byID }
        let ordered = byID.values.sorted {
            ($0.queuePosition, $0.id) < ($1.queuePosition, $1.id)
        }
        if ordered != torrents { torrents = ordered }
    }

    // MARK: - Actions

    public func perform(_ action: TorrentAction, on ids: Set<Int>) async {
        guard !ids.isEmpty else { return }
        await run { try await self.client.perform(action, ids: .set(ids)) }
    }

    /// Runs `action` on every torrent (e.g. "Start all", "Stop all").
    public func performOnAll(_ action: TorrentAction) async {
        await run { try await self.client.perform(action, ids: nil) }
    }

    public func moveInQueue(_ move: QueueMove, ids: Set<Int>) async {
        guard !ids.isEmpty else { return }
        await run { try await self.client.moveInQueue(move, ids: .set(ids)) }
    }

    public func remove(_ ids: Set<Int>, deleteData: Bool) async {
        guard !ids.isEmpty else { return }
        await run { try await self.client.remove(ids: .set(ids), deleteLocalData: deleteData) }
    }

    /// Turns the alternate ("turtle") speed limits on or off.
    public func setAlternateSpeedEnabled(_ enabled: Bool) async {
        let previous = session?.altSpeedEnabled
        session?.altSpeedEnabled = enabled
        var update = SessionUpdate()
        update.altSpeedEnabled = enabled
        do {
            try await client.sessionSet(update)
        } catch {
            if let previous { session?.altSpeedEnabled = previous }
            actionError = error.localizedDescription
        }
    }

    // MARK: - Actions that report errors to the caller (used by sheets)

    public func add(_ request: TorrentAddRequest) async throws -> TorrentAddResult {
        let result = try await client.add(request)
        try? await refreshTorrents()
        return result
    }

    public func setLocation(_ ids: Set<Int>, location: String, moveData: Bool) async throws {
        try await client.setLocation(ids: .set(ids), location: location, move: moveData)
        try? await refreshTorrents()
    }

    /// Renames a torrent's top-level file or folder (and with it the torrent).
    public func rename(_ id: Int, to newName: String) async throws {
        guard let torrent = torrent(id: id) else { return }
        _ = try await client.renamePath(id: id, path: torrent.name, name: newName)
        try? await refreshTorrents()
    }

    public func update(_ ids: Set<Int>, settings: TorrentSettingsUpdate) async throws {
        guard !ids.isEmpty else { return }
        try await client.torrentSet(ids: .set(ids), settings)
        try? await refreshTorrents()
    }

    /// Changes daemon settings and reloads them.
    public func updateSession(_ update: SessionUpdate) async throws {
        if !update.isEmpty {
            try await client.sessionSet(update)
        }
        session = try await client.sessionGet()
    }

    public func freeSpace(at path: String) async throws -> FreeSpace {
        try await client.freeSpace(path: path)
    }

    /// Folders in use by torrents, plus the default download folder, for location suggestions.
    public var knownFolders: [String] {
        var folders = Set(torrents.map(\.normalizedDownloadDir))
        if let dir = session?.downloadDir, !dir.isEmpty { folders.insert(dir) }
        return folders.filter { !$0.isEmpty }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private func run(_ operation: () async throws -> Void) async {
        do {
            try await operation()
            // Show the effect right away instead of waiting for the next poll.
            try await refreshTorrents()
        } catch is CancellationError {
            return
        } catch {
            actionError = error.localizedDescription
        }
    }
}
