import SwiftUI
import TransmissionKit

/// The torrent list. Every row gives the name a full-width first line; the details follow below,
/// as aligned columns on iPad (regular width) and as a compact summary on iPhone.
///
/// A `Table` would offer column headers, but its columns cannot be resized on iPadOS, which left
/// too little room for long torrent names. Sorting is offered through the "Sort By" menu instead.
struct TorrentListView: View {
    let store: TorrentStore
    let torrents: [Torrent]
    @Binding var selection: Set<Int>
    /// Details shown below the name in regular width.
    let details: [ListDetail]
    /// Whether the details panel covers the bottom of the list; when it appears, the list scrolls
    /// the selected torrent into view.
    var detailsVisible = false
    /// Called when a row is tapped in regular width, even if it is selected already.
    var onRowTap: () -> Void = {}

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.editMode) private var editMode
    @Environment(\.torrentUIActions) private var actions

    /// In compact width the list selects only in Edit mode: with a selection binding, tapping a
    /// row would select it instead of following its link to the details page.
    private var listSelection: Binding<Set<Int>>? {
        if sizeClass == .compact && editMode?.wrappedValue.isEditing != true {
            return nil
        }
        return $selection
    }

    var body: some View {
        ScrollViewReader { proxy in
            list
                .onChange(of: detailsVisible) { _, visible in
                    if visible { revealSelection(with: proxy) }
                }
        }
    }

    /// Scrolls as little as needed to show the selected torrent (the first one, if several)
    /// above the details panel, once the panel has taken its space.
    private func revealSelection(with proxy: ScrollViewProxy) {
        guard let id = torrents.first(where: { selection.contains($0.id) })?.id else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(80))
            withAnimation { proxy.scrollTo(id) }
        }
    }

    private var list: some View {
        List(selection: listSelection) {
            ForEach(torrents) { torrent in
                row(for: torrent)
                    .swipeActions(edge: .leading) {
                        if torrent.status == .stopped {
                            Button("Start", systemImage: "play.fill") {
                                Task { await store.perform(.start, on: [torrent.id]) }
                            }
                            .tint(.green)
                        } else {
                            Button("Stop", systemImage: "pause.fill") {
                                Task { await store.perform(.stop, on: [torrent.id]) }
                            }
                            .tint(.orange)
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        // Not role: .destructive, which would remove the row before confirmation.
                        Button("Remove", systemImage: "trash") {
                            actions.remove([torrent.id])
                        }
                        .tint(.red)
                    }
            }
        }
        .listStyle(.plain)
        .contextMenu(forSelectionType: Int.self) { ids in
            if !ids.isEmpty {
                TorrentActionsMenu(store: store, ids: ids)
            }
        }
        .overlay { emptyState }
    }

    @ViewBuilder
    private func row(for torrent: Torrent) -> some View {
        if sizeClass == .compact {
            // iPhone: tapping pushes the details.
            NavigationLink(value: torrent.id) {
                TorrentRowView(torrent: torrent)
            }
        } else {
            // iPad: selection drives the details panel; a tap also reopens a closed panel.
            TorrentWideRowView(torrent: torrent, details: details)
                .simultaneousGesture(TapGesture().onEnded { onRowTap() })
        }
    }

    // MARK: - Empty and error states

    @ViewBuilder
    private var emptyState: some View {
        if torrents.isEmpty {
            switch store.state {
            case .idle, .connecting:
                ProgressView("Connecting…")
            case .failed(let message) where store.torrents.isEmpty:
                ContentUnavailableView {
                    Label("Cannot Connect", systemImage: "exclamationmark.icloud")
                } description: {
                    Text(message)
                } actions: {
                    Button("Try Again") {
                        store.stopPolling()
                        store.startPolling()
                    }
                    .buttonStyle(.borderedProminent)
                }
            default:
                if store.torrents.isEmpty {
                    ContentUnavailableView("No Torrents", systemImage: "tray", description: Text("There are no torrents on this server."))
                } else {
                    ContentUnavailableView("No Matching Torrents", systemImage: "line.3.horizontal.decrease.circle", description: Text("No torrents match the current filter."))
                }
            }
        }
    }
}

/// Row used in the compact list (iPhone).
struct TorrentRowView: View {
    let torrent: Torrent

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TorrentNameLine(torrent: torrent, lineLimit: 2)
            ProgressView(value: torrent.displayProgress)
                .tint(torrent.statusColor)
            Text(torrent.progressSummary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack {
                Text(torrent.hasError ? torrent.errorString : torrent.statusText)
                    .foregroundStyle(torrent.hasError ? .red : .secondary)
                    .lineLimit(1)
                Spacer()
                if torrent.rateDownload > 0 {
                    Label(Format.speed(torrent.rateDownload), systemImage: "arrow.down")
                }
                if torrent.rateUpload > 0 {
                    Label(Format.speed(torrent.rateUpload), systemImage: "arrow.up")
                }
            }
            .font(.caption)
            .labelStyle(.titleAndIcon)
            .monospacedDigit()
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// Row used in regular width (iPad, Mac): the name across the full width, then the chosen
/// details in fixed-width cells so they line up from row to row like table columns. When the
/// space is too narrow, details are dropped from the end of the list.
struct TorrentWideRowView: View {
    let torrent: Torrent
    let details: [ListDetail]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            TorrentNameLine(torrent: torrent, lineLimit: 1)
            if !details.isEmpty {
                ViewThatFits(in: .horizontal) {
                    ForEach((1...details.count).reversed(), id: \.self) { count in
                        line(Array(details.prefix(count)))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }

    private func line(_ details: [ListDetail]) -> some View {
        HStack(spacing: 14) {
            ForEach(details) { detail in
                cell(detail)
                    .frame(width: detail.width, alignment: detail == .size ? .trailing : .leading)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private func cell(_ detail: ListDetail) -> some View {
        switch detail {
        case .progress:
            HStack(spacing: 6) {
                ProgressView(value: torrent.displayProgress)
                    .tint(torrent.statusColor)
                Text(Format.percent(torrent.displayProgress))
                    .frame(width: 46, alignment: .trailing)
            }
        case .size:
            Text(Format.bytes(torrent.sizeWhenDone))
        case .status:
            Text(torrent.hasError ? torrent.errorString : torrent.statusText)
                .foregroundStyle(torrent.statusColor)
        case .downloadSpeed:
            label(Format.speed(torrent.rateDownload), "arrow.down")
        case .uploadSpeed:
            label(Format.speed(torrent.rateUpload), "arrow.up")
        case .eta:
            label(Format.eta(torrent.eta), "clock")
        case .ratio:
            label(Format.ratio(torrent.uploadRatio), "arrow.up.arrow.down")
        case .peers:
            label("\(torrent.peersSendingToUs) / \(torrent.peersGettingFromUs)", "person.2")
        case .uploaded:
            label(Format.bytes(torrent.uploadedEver), "arrow.up.circle")
        case .added:
            label(torrent.addedDate.map { $0.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits)) } ?? "–", "calendar")
        case .completed:
            label(torrent.doneDate.map { $0.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits)) } ?? "–", "checkmark.circle")
        case .location:
            label(torrent.normalizedDownloadDir, "folder")
                .truncationMode(.head)
        case .tracker:
            label(torrent.trackerHosts.first ?? "–", "antenna.radiowaves.left.and.right")
        case .labels:
            label(torrent.labels.isEmpty ? "–" : torrent.labels.joined(separator: ", "), "tag")
        }
    }

    private func label(_ text: String, _ systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .labelStyle(.titleAndIcon)
    }
}

/// Status icon and torrent name.
struct TorrentNameLine: View {
    let torrent: Torrent
    let lineLimit: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: torrent.statusSymbol)
                .foregroundStyle(torrent.statusColor)
                .imageScale(.small)
                .accessibilityHidden(true)
            Text(torrent.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(lineLimit)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
