import SwiftUI
import TransmissionKit

/// transgui's info pane: General, Trackers, Peers, Files and Pieces.
struct TorrentDetailView: View {
    let store: TorrentStore
    let torrentID: Int

    enum Tab: String, CaseIterable, Identifiable {
        case general, trackers, peers, files, pieces
        var id: Self { self }

        var title: String {
            switch self {
            case .general: String(localized: "General")
            case .trackers: String(localized: "Trackers")
            case .peers: String(localized: "Peers")
            case .files: String(localized: "Files")
            case .pieces: String(localized: "Pieces")
            }
        }
    }

    /// Shown in the bottom panel below the torrent list rather than as a pushed page.
    var embedded = false
    /// Closes the bottom panel; only used when `embedded`.
    var onClose: (() -> Void)?

    @AppStorage("detailTab") private var tab: Tab = .general
    @State private var model: TorrentDetailModel?

    var body: some View {
        if let torrent = store.torrent(id: torrentID) {
            if embedded {
                content(torrent)
            } else {
                content(torrent)
                    .navigationTitle(torrent.name)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) { actionsMenu }
                    }
            }
        } else {
            ContentUnavailableView("Torrent Removed", systemImage: "questionmark.folder", description: Text("This torrent is no longer on the server."))
        }
    }

    private var tabPicker: some View {
        Picker("Section", selection: $tab) {
            ForEach(Tab.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }

    private var actionsMenu: some View {
        Menu("Actions", systemImage: "ellipsis") {
            TorrentActionsMenu(store: store, ids: [torrentID])
        }
    }

    /// Tabs and the torrent's actions in one row, for the bottom panel. No name: the panel
    /// always shows the torrent selected in the list right above it.
    private var panelHeader: some View {
        HStack(spacing: 12) {
            tabPicker
                .fixedSize()
            Spacer(minLength: 0)
            actionsMenu
                .labelStyle(.iconOnly)
                .menuStyle(.button)
                .buttonStyle(.borderless)
            if let onClose {
                Button("Close Details", systemImage: "xmark", action: onClose)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
    }

    private func content(_ torrent: Torrent) -> some View {
        VStack(spacing: 0) {
            if embedded {
                panelHeader
            } else {
                tabPicker
                    .padding(.horizontal)
                    .padding(.vertical, 8)
            }

            Group {
                switch tab {
                case .general:
                    GeneralTab(torrent: torrent, columns: embedded)
                case .trackers, .peers, .files, .pieces:
                    if let model, let details = model.details {
                        switch tab {
                        case .trackers: TrackersTab(model: model, details: details)
                        case .peers: PeersTab(peers: details.peers)
                        case .files: FilesTab(model: model, details: details)
                        default: PiecesTab(torrent: torrent, details: details)
                        }
                    } else if let error = model?.loadError {
                        ContentUnavailableView("Cannot Load Details", systemImage: "exclamationmark.triangle", description: Text(error))
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
        .task(id: torrentID) {
            let model = TorrentDetailModel(torrentID: torrentID, store: store)
            self.model = model
            await model.run()
        }
        .alert(
            "Action Failed",
            isPresented: Binding(get: { model?.actionError != nil }, set: { if !$0 { model?.actionError = nil } }),
            presenting: model?.actionError
        ) { _ in
            Button("OK") {}
        } message: { message in
            Text(message)
        }
    }
}

// MARK: - General

private struct GeneralTab: View {
    let torrent: Torrent
    /// Side-by-side cards for the wide, short bottom panel instead of one long form.
    var columns = false

    var body: some View {
        if columns {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if torrent.hasError { errorLabel }
                    summary
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 12) {
                            card("Transfer") { transferRows }
                                .frame(minWidth: 280)
                            card("Torrent") { torrentRows }
                                .frame(minWidth: 320)
                        }
                        VStack(spacing: 12) {
                            card("Transfer") { transferRows }
                            card("Torrent") { torrentRows }
                        }
                    }
                }
                .padding([.horizontal, .bottom])
                .padding(.top, 4)
            }
            .background(Color(.systemGroupedBackground))
        } else {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(torrent.name)
                            .font(.headline)
                            .textSelection(.enabled)
                        summary
                    }
                    .padding(.vertical, 4)
                }
                if torrent.hasError {
                    Section("Error") { errorLabel }
                }
                Section("Transfer") { transferRows }
                Section("Torrent") { torrentRows }
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 6) {
            ProgressView(value: torrent.displayProgress)
                .tint(torrent.statusColor)
            Text(torrent.progressSummary)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var errorLabel: some View {
        Label(torrent.errorString, systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(torrent.error == .trackerWarning ? .orange : .red)
    }

    private func card(_ title: LocalizedStringKey, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            VStack(alignment: .leading, spacing: 6) {
                rows()
            }
            .font(.subheadline)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 12))
        }
    }

    @ViewBuilder
    private var transferRows: some View {
        Group {
            LabeledContent("Status", value: torrent.statusText)
            LabeledContent("Remaining", value: Format.bytes(torrent.leftUntilDone))
            LabeledContent("Time Remaining", value: Format.eta(torrent.eta))
            LabeledContent("Downloaded", value: Format.bytes(torrent.downloadedEver))
            LabeledContent("Uploaded", value: Format.bytes(torrent.uploadedEver))
            LabeledContent("Ratio", value: Format.ratio(torrent.uploadRatio))
            LabeledContent("Wasted", value: Format.bytes(torrent.corruptEver))
            LabeledContent("Download Speed", value: Format.speed(torrent.rateDownload))
            LabeledContent("Upload Speed", value: Format.speed(torrent.rateUpload))
            LabeledContent("Seeds", value: torrent.peersSendingToUs.formatted())
            LabeledContent("Peers", value: String(localized: "\(torrent.peersGettingFromUs) of \(torrent.peersConnected) connected"))
            LabeledContent("Seeding Time", value: Format.duration(torrent.secondsSeeding))
        }
        .monospacedDigit()
    }

    @ViewBuilder
    private var torrentRows: some View {
        LabeledContent("Total Size", value: Format.bytes(torrent.totalSize))
        if torrent.pieceCount > 0 {
            LabeledContent("Pieces", value: String(localized: "\(torrent.pieceCount) × \(Format.bytes(torrent.pieceSize))"))
        }
        LabeledContent("Location") {
            Text(torrent.downloadDir).textSelection(.enabled)
        }
        LabeledContent("Hash") {
            Text(torrent.hashString)
                .font(.caption.monospaced())
                .textSelection(.enabled)
        }
        LabeledContent("Private", value: torrent.isPrivate ? String(localized: "Yes") : String(localized: "No"))
        if !torrent.labels.isEmpty {
            LabeledContent("Labels", value: torrent.labels.joined(separator: ", "))
        }
        if !torrent.comment.isEmpty {
            LabeledContent("Comment") {
                Text(torrent.comment).textSelection(.enabled)
            }
        }
        if !torrent.creator.isEmpty {
            LabeledContent("Created By", value: torrent.creator)
        }
        LabeledContent("Created", value: Format.date(torrent.dateCreated))
        LabeledContent("Added", value: Format.date(torrent.addedDate))
        LabeledContent("Completed", value: Format.date(torrent.doneDate))
        LabeledContent("Last Activity", value: Format.date(torrent.activityDate))
    }
}

// MARK: - Trackers

private struct TrackersTab: View {
    let model: TorrentDetailModel
    let details: TorrentDetails

    @State private var editor: TrackerEditor?
    @State private var editorText = ""

    private struct TrackerEditor: Identifiable {
        /// `nil` when adding.
        var trackerID: Int?
        var id: String { trackerID.map(String.init) ?? "new" }
    }

    var body: some View {
        List {
            ForEach(details.trackerStats.sorted { ($0.tier, $0.id) < ($1.tier, $1.id) }) { tracker in
                TrackerRow(tracker: tracker)
                    .contextMenu {
                        Button("Edit…", systemImage: "pencil") { edit(tracker) }
                        Button("Remove", systemImage: "trash", role: .destructive) {
                            Task { await model.removeTrackers(ids: [tracker.id]) }
                        }
                    }
                    .swipeActions {
                        Button("Remove", systemImage: "trash", role: .destructive) {
                            Task { await model.removeTrackers(ids: [tracker.id]) }
                        }
                        Button("Edit", systemImage: "pencil") { edit(tracker) }
                            .tint(.blue)
                    }
            }
            Section {
                Button("Add Tracker…", systemImage: "plus") {
                    editorText = ""
                    editor = TrackerEditor(trackerID: nil)
                }
                Button("Ask Trackers for More Peers", systemImage: "antenna.radiowaves.left.and.right") {
                    Task { await model.store.perform(.reannounce, on: [model.torrentID]) }
                }
            }
        }
        .overlay {
            if details.trackerStats.isEmpty {
                ContentUnavailableView("No Trackers", systemImage: "antenna.radiowaves.left.and.right.slash")
            }
        }
        .alert(
            editor?.trackerID == nil ? "Add Tracker" : "Edit Tracker",
            isPresented: Binding(get: { editor != nil }, set: { if !$0 { editor = nil } }),
            presenting: editor
        ) { editor in
            TextField("Announce URL", text: $editorText)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Cancel", role: .cancel) {}
            Button(editor.trackerID == nil ? "Add" : "Save") {
                let url = editorText
                Task {
                    if let id = editor.trackerID {
                        await model.replaceTracker(id: id, with: url)
                    } else {
                        await model.addTrackers(url.components(separatedBy: .whitespacesAndNewlines))
                    }
                }
            }
        }
    }

    private func edit(_ tracker: TrackerStat) {
        editorText = tracker.announce
        editor = TrackerEditor(trackerID: tracker.id)
    }
}

private struct TrackerRow: View {
    let tracker: TrackerStat

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(tracker.host)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("Tier \(tracker.tier + 1)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(tracker.announce)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
            if tracker.hasAnnounced {
                Label(
                    tracker.lastAnnounceResult.isEmpty ? String(localized: "No result") : tracker.lastAnnounceResult,
                    systemImage: tracker.lastAnnounceSucceeded ? "checkmark.circle" : "exclamationmark.triangle"
                )
                .font(.caption)
                .foregroundStyle(tracker.lastAnnounceSucceeded ? Color.secondary : Color.red)
            }
            HStack(spacing: 12) {
                Label(count(tracker.seederCount), systemImage: "arrow.up.circle")
                    .help("Seeders")
                Label(count(tracker.leecherCount), systemImage: "arrow.down.circle")
                    .help("Leechers")
                Label(count(tracker.downloadCount), systemImage: "checkmark.circle")
                    .help("Downloads")
            }
            .labelStyle(.titleAndIcon)
            .lineLimit(1)
            .fixedSize()
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            if let next = tracker.nextAnnounceTime, next > .now {
                Text("Next update \(next, format: .relative(presentation: .named))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private func count(_ value: Int) -> String {
        value < 0 ? "–" : value.formatted()
    }
}

// MARK: - Peers

private struct PeersTab: View {
    let peers: [Peer]

    var body: some View {
        List(peers.sorted { $0.rateToClient + $0.rateToPeer > $1.rateToClient + $1.rateToPeer }) { peer in
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(peer.address)
                        .font(.subheadline.monospaced())
                        .textSelection(.enabled)
                    if peer.isEncrypted {
                        Image(systemName: "lock.fill")
                            .foregroundStyle(.secondary)
                            .imageScale(.small)
                            .accessibilityLabel("Encrypted")
                    }
                    Spacer()
                    Text(peer.clientName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                HStack(spacing: 12) {
                    ProgressView(value: peer.progress)
                        .frame(width: 80)
                    Text(Format.percent(peer.progress))
                    Label(Format.speed(peer.rateToClient), systemImage: "arrow.down")
                    Label(Format.speed(peer.rateToPeer), systemImage: "arrow.up")
                    Spacer()
                    Text(peer.flagStr)
                        .font(.caption.monospaced())
                        .help("Transmission peer flags")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }
            .padding(.vertical, 2)
        }
        .overlay {
            if peers.isEmpty {
                ContentUnavailableView("No Peers", systemImage: "person.2.slash", description: Text("This torrent is not connected to any peers."))
            }
        }
    }
}

// MARK: - Files

private struct FilesTab: View {
    let model: TorrentDetailModel
    let details: TorrentDetails

    @State private var renaming: FileTreeNode?
    @State private var newName = ""

    var body: some View {
        let tree = FileTreeNode.displayTree(of: details.files)
        let filesByIndex = Dictionary(details.files.map { ($0.index, $0) }, uniquingKeysWith: { a, _ in a })
        List {
            OutlineGroup(tree, children: \.children) { node in
                FileRow(node: node, files: node.fileIndices.compactMap { filesByIndex[$0] }) { wanted in
                    Task { await model.setWanted(wanted, files: node.fileIndices) }
                }
                .contextMenu {
                    Button("Download", systemImage: "checkmark.square") {
                        Task { await model.setWanted(true, files: node.fileIndices) }
                    }
                    Button("Don’t Download", systemImage: "square") {
                        Task { await model.setWanted(false, files: node.fileIndices) }
                    }
                    Picker("Priority", systemImage: "arrow.up.arrow.down", selection: Binding(
                        get: { commonPriority(node, filesByIndex) },
                        set: { priority in
                            guard let priority else { return }
                            Task { await model.setPriority(priority, files: node.fileIndices) }
                        }
                    )) {
                        ForEach(Priority.allCases.reversed(), id: \.self) { priority in
                            Label(priority.title, systemImage: priority.symbol).tag(Optional(priority))
                        }
                    }
                    .pickerStyle(.menu)
                    Button("Rename…", systemImage: "pencil") {
                        newName = node.name
                        renaming = node
                    }
                }
            }
        }
        .alert(
            "Rename",
            isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
            presenting: renaming
        ) { node in
            TextField("Name", text: $newName)
                .autocorrectionDisabled()
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                let name = newName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty, name != node.name else { return }
                Task { await model.rename(path: node.path, to: name) }
            }
        } message: { node in
            Text(node.isFolder ? "Enter a new name for the folder." : "Enter a new name for the file.")
        }
        .overlay {
            if details.files.isEmpty {
                ContentUnavailableView("No Files", systemImage: "doc", description: Text("The file list is not available yet."))
            }
        }
    }

    private func commonPriority(_ node: FileTreeNode, _ files: [Int: TorrentFile]) -> Priority? {
        let priorities = Set(node.fileIndices.compactMap { files[$0]?.priority })
        return priorities.count == 1 ? priorities.first : nil
    }
}

/// One file or folder with a "wanted" checkbox.
struct FileRow: View {
    let node: FileTreeNode
    let files: [TorrentFile]
    /// Off when choosing files before adding a torrent.
    var showsProgress = true
    let setWanted: (Bool) -> Void

    private var wantedState: CheckState {
        let wanted = files.filter(\.wanted).count
        return wanted == files.count ? .on : (wanted == 0 ? .off : .mixed)
    }

    var body: some View {
        HStack(spacing: 10) {
            CheckBox(state: wantedState) { setWanted(wantedState != .on) }
            Image(systemName: node.isFolder ? "folder" : "doc")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(node.name)
                    .lineLimit(2)
                    .truncationMode(.middle)
                HStack(spacing: 8) {
                    Text(Format.bytes(node.length))
                    if showsProgress, wantedState != .off {
                        Text(Format.percent(node.progress))
                    }
                    if let priority = Set(files.map(\.priority)).count == 1 ? files.first?.priority : nil, priority != .normal {
                        Label(priority.title, systemImage: priority.symbol)
                            .labelStyle(.titleAndIcon)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }
        }
        .opacity(wantedState == .off ? 0.6 : 1)
    }
}

enum CheckState { case on, off, mixed }

struct CheckBox: View {
    let state: CheckState
    let action: () -> Void

    private var symbol: String {
        switch state {
        case .on: "checkmark.square.fill"
        case .off: "square"
        case .mixed: "minus.square.fill"
        }
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .imageScale(.large)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(state == .on ? "Download" : "Don’t download")
    }
}

// MARK: - Pieces

private struct PiecesTab: View {
    let torrent: Torrent
    let details: TorrentDetails

    /// Above this count, several pieces are drawn as one block shaded by completeness.
    private let maxBlocks = 2_500

    var body: some View {
        let count = details.pieceCount
        let piecesPerBlock = max(1, Int((Double(count) / Double(maxBlocks)).rounded(.up)))
        let blocks = count == 0 ? 0 : (count + piecesPerBlock - 1) / piecesPerBlock
        let have = (0..<count).reduce(0) { $0 + (details.hasPiece($1) ? 1 : 0) }

        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("\(have.formatted()) of \(count.formatted()) pieces (\(Format.bytes(torrent.pieceSize)) each)")
                    .font(.subheadline)
                if piecesPerBlock > 1 {
                    Text("Each block represents \(piecesPerBlock) pieces.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                PieceGrid(blocks: blocks) { block in
                    let start = block * piecesPerBlock
                    let end = min(count, start + piecesPerBlock)
                    let present = (start..<end).reduce(0) { $0 + (details.hasPiece($1) ? 1 : 0) }
                    return Double(present) / Double(max(1, end - start))
                }
            }
            .padding()
        }
        .overlay {
            if count == 0 {
                ContentUnavailableView("No Pieces", systemImage: "square.grid.3x3", description: Text("Piece information is not available yet."))
            }
        }
    }
}

private struct PieceGrid: View {
    let blocks: Int
    let fraction: (Int) -> Double

    @State private var width: CGFloat = 300

    var body: some View {
        let size = cellSize(for: width)
        let columns = max(1, Int(width / size))
        let rows = (blocks + columns - 1) / columns
        Canvas { context, _ in
            for block in 0..<blocks {
                let rect = CGRect(
                    x: CGFloat(block % columns) * size,
                    y: CGFloat(block / columns) * size,
                    width: size - 1,
                    height: size - 1
                )
                let value = fraction(block)
                context.fill(Path(rect), with: .color(.gray.opacity(0.2)))
                if value > 0 {
                    context.fill(Path(rect), with: .color(.accentColor.opacity(0.25 + 0.75 * value)))
                }
            }
        }
        .frame(height: CGFloat(rows) * size)
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityLabel("Piece map")
    }

    private func cellSize(for width: CGFloat) -> CGFloat {
        // Fit all blocks into roughly a square area.
        guard blocks > 0, width > 0 else { return 8 }
        return max(3, min(14, (width * width / CGFloat(blocks)).squareRoot()))
    }
}
