import SwiftUI
import TransmissionKit
import UIKit

/// Actions on a set of torrents, used in context menus, the toolbar and the detail view.
struct TorrentActionsMenu: View {
    let store: TorrentStore
    let ids: Set<Int>

    @Environment(\.torrentUIActions) private var actions

    var body: some View {
        Section {
            Button("Start", systemImage: "play") { perform(.start) }
            Button("Force Start", systemImage: "forward") { perform(.startNow) }
            Button("Stop", systemImage: "pause") { perform(.stop) }
        }
        Section {
            Button("Properties…", systemImage: "slider.horizontal.3") { actions.showProperties(ids) }
            Button("Set Location…", systemImage: "folder") { actions.setLocation(ids) }
            if ids.count == 1, let id = ids.first {
                Button("Rename…", systemImage: "pencil") { actions.rename(id) }
            }
        }
        Section {
            Button("Verify Local Data", systemImage: "checkmark.shield") { perform(.verify) }
            Button("Ask Trackers for More Peers", systemImage: "antenna.radiowaves.left.and.right") { perform(.reannounce) }
            Menu("Queue", systemImage: "list.number") {
                Button("Move to Top", systemImage: "arrow.up.to.line") { move(.top) }
                Button("Move Up", systemImage: "arrow.up") { move(.up) }
                Button("Move Down", systemImage: "arrow.down") { move(.down) }
                Button("Move to Bottom", systemImage: "arrow.down.to.line") { move(.bottom) }
            }
        }
        Section {
            Button(ids.count == 1 ? "Copy Magnet Link" : "Copy Magnet Links", systemImage: "link") {
                let links = ids.sorted().compactMap { store.torrent(id: $0)?.magnetLink }.filter { !$0.isEmpty }
                UIPasteboard.general.string = links.joined(separator: "\n")
            }
            Button("Remove…", systemImage: "trash", role: .destructive) {
                actions.remove(ids)
            }
        }
    }

    private func perform(_ action: TorrentAction) {
        Task { await store.perform(action, on: ids) }
    }

    private func move(_ move: QueueMove) {
        Task { await store.moveInQueue(move, ids: ids) }
    }
}
