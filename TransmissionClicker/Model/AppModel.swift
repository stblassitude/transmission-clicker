import Foundation
import Observation
import SwiftUI
import TransmissionKit

/// App-wide state: saved connections and the store of the active connection.
@Observable
final class AppModel {
    private(set) var profiles: [ConnectionProfile] = []
    private(set) var activeProfile: ConnectionProfile?
    private(set) var store: TorrentStore?

    /// Seconds between refreshes while the app is in the foreground.
    var refreshInterval: Double {
        didSet {
            defaults.set(refreshInterval, forKey: Keys.refreshInterval)
            store?.refreshInterval = .seconds(refreshInterval)
        }
    }

    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private let defaults: UserDefaults

    private enum Keys {
        static let lastConnection = "lastConnectionID"
        static let refreshInterval = "refreshInterval"
    }

    init(fileURL: URL = AppModel.defaultFileURL, defaults: UserDefaults = .standard) {
        self.fileURL = fileURL
        self.defaults = defaults
        let interval = defaults.double(forKey: Keys.refreshInterval)
        refreshInterval = interval > 0 ? interval : 3
        loadProfiles()
        // Reconnect to the connection used last, like transgui does on start.
        if let lastID = defaults.string(forKey: Keys.lastConnection).flatMap(UUID.init(uuidString:)),
           let profile = profiles.first(where: { $0.id == lastID }) {
            connect(profile)
        }
    }

    static var defaultFileURL: URL {
        URL.applicationSupportDirectory.appending(path: "connections.json")
    }

    // MARK: - Connections

    func connect(_ profile: ConnectionProfile) {
        store?.stopPolling()
        let configuration = profile.serverConfiguration(password: Keychain.password(for: profile.id))
        let store = TorrentStore(client: TransmissionClient(configuration: configuration), refreshInterval: .seconds(refreshInterval))
        self.store = store
        activeProfile = profile
        defaults.set(profile.id.uuidString, forKey: Keys.lastConnection)
        store.startPolling()
    }

    func disconnect() {
        store?.stopPolling()
        store = nil
        activeProfile = nil
        defaults.removeObject(forKey: Keys.lastConnection)
    }

    /// Adds or updates a profile. Reconnects if it is the active one.
    func save(_ profile: ConnectionProfile, password: String?) {
        var profile = profile
        if profile.name.trimmingCharacters(in: .whitespaces).isEmpty { profile.name = profile.host }
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[index] = profile
        } else {
            profiles.append(profile)
        }
        Keychain.setPassword(profile.requiresAuthentication ? password : nil, for: profile.id)
        saveProfiles()
        if activeProfile?.id == profile.id { connect(profile) }
    }

    func delete(_ profile: ConnectionProfile) {
        if activeProfile?.id == profile.id { disconnect() }
        profiles.removeAll { $0.id == profile.id }
        Keychain.setPassword(nil, for: profile.id)
        saveProfiles()
    }

    func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        profiles.move(fromOffsets: source, toOffset: destination)
        saveProfiles()
    }

    // MARK: - Persistence

    private func loadProfiles() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        profiles = (try? JSONDecoder().decode([ConnectionProfile].self, from: data)) ?? []
    }

    private func saveProfiles() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(profiles).write(to: fileURL, options: .atomic)
        } catch {
            assertionFailure("Could not save connections: \(error)")
        }
    }
}
