import SwiftUI
import TransmissionKit

/// transgui's filter pane: status, labels, folders and trackers, with counts.
struct SidebarView: View {
    let store: TorrentStore
    let profile: ConnectionProfile
    @Binding var selection: SidebarFilter?
    @Binding var showConnections: Bool

    @Environment(AppModel.self) private var model

    var body: some View {
        let counts = FilterCounts(torrents: store.torrents)
        List(selection: $selection) {
            Section("Status") {
                ForEach(StatusFilter.allCases) { filter in
                    row(filter.title, symbol: filter.symbol, count: counts.status[filter] ?? 0)
                        .tag(SidebarFilter.status(filter))
                }
            }
            if !counts.labels.isEmpty {
                Section("Labels") {
                    ForEach(counts.labels, id: \.name) { entry in
                        row(entry.name, symbol: "tag", count: entry.count)
                            .tag(SidebarFilter.label(entry.name))
                    }
                }
            }
            if !counts.folders.isEmpty {
                Section("Folders") {
                    ForEach(counts.folders, id: \.path) { entry in
                        row(entry.path.lastPathComponentForDisplay, symbol: "folder", count: entry.count)
                            .tag(SidebarFilter.folder(entry.path))
                            .help(entry.path)
                    }
                }
            }
            if !counts.trackers.isEmpty {
                Section("Trackers") {
                    ForEach(counts.trackers, id: \.host) { entry in
                        row(entry.host, symbol: "antenna.radiowaves.left.and.right", count: entry.count)
                            .tag(SidebarFilter.tracker(entry.host))
                    }
                }
            }
        }
        .navigationTitle(profile.displayName)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                connectionMenu
            }
        }
    }

    private func row(_ title: String, symbol: String, count: Int) -> some View {
        Label(title, systemImage: symbol)
            .badge(count)
            .lineLimit(1)
    }

    private var connectionMenu: some View {
        Menu("Connections", systemImage: "server.rack") {
            Section("Connect To") {
                ForEach(model.profiles) { other in
                    Button {
                        model.connect(other)
                    } label: {
                        if other.id == profile.id {
                            Label(other.displayName, systemImage: "checkmark")
                        } else {
                            Text(other.displayName)
                        }
                    }
                }
            }
            Button("Manage Connections…", systemImage: "list.bullet") {
                showConnections = true
            }
            Button("Disconnect", systemImage: "xmark.circle") {
                model.disconnect()
            }
        }
    }
}
