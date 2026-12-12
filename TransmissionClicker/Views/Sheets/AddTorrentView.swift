import SwiftUI
import TransmissionKit

/// Adds a torrent from a magnet link/URL or from the contents of a .torrent file.
struct AddTorrentView: View {
    enum Source: Hashable {
        case link(String)
        case file(name: String, data: Data)
    }

    let store: TorrentStore
    let profileID: UUID

    @Environment(\.dismiss) private var dismiss
    @State private var link: String
    @State private var metainfo: TorrentMetainfo?
    @State private var metainfoData: Data?
    @State private var parseError: String?
    @State private var destination: String
    @State private var startTorrent: Bool
    @State private var priority = Priority.normal
    @State private var unwanted = Set<Int>()
    @State private var isAdding = false
    @State private var error: String?
    @State private var duplicateName: String?

    private let isFile: Bool

    init(source: Source, store: TorrentStore, profileID: UUID) {
        self.store = store
        self.profileID = profileID
        _destination = State(initialValue: FolderHistory.folders(for: profileID).first ?? store.session?.downloadDir ?? "")
        _startTorrent = State(initialValue: store.session?.startAddedTorrents ?? true)
        switch source {
        case .link(let link):
            _link = State(initialValue: link)
            isFile = false
        case .file(_, let data):
            _link = State(initialValue: "")
            isFile = true
            _metainfoData = State(initialValue: data)
            do {
                _metainfo = State(initialValue: try TorrentMetainfo(data: data))
            } catch {
                _parseError = State(initialValue: error.localizedDescription)
            }
        }
    }

    private var trimmedLink: String { link.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var canAdd: Bool {
        guard !isAdding, destination.hasPrefix("/") else { return false }
        if isFile { return metainfo != nil && unwanted.count < (metainfo?.files.count ?? 0) }
        return !trimmedLink.isEmpty
    }

    var body: some View {
        Form {
            if isFile {
                fileSection
            } else {
                Section {
                    TextField("Magnet Link or URL", text: $link, prompt: Text("magnet:?xt=urn:btih:…"), axis: .vertical)
                        .lineLimit(2...5)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    PasteButton(payloadType: String.self) { strings in
                        if let first = strings.first { link = first }
                    }
                } header: {
                    Text("Link")
                } footer: {
                    Text("The server downloads the torrent itself, so the link must be reachable from the server.")
                }
            }

            Section("Destination") {
                FolderField(title: "Download To", path: $destination, store: store, profileID: profileID)
                if let metainfo {
                    LabeledContent("Selected Size", value: Format.bytes(selectedSize(of: metainfo)))
                        .monospacedDigit()
                }
            }

            Section {
                Toggle("Start Downloading", isOn: $startTorrent)
                Picker("Priority", selection: $priority) {
                    ForEach(Priority.allCases.reversed(), id: \.self) { Text($0.title).tag($0) }
                }
            }

            if let metainfo, metainfo.files.count > 1 {
                filesSection(metainfo)
            }

            if let error {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle(isFile ? "Add Torrent File" : "Add Torrent Link")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                if isAdding {
                    ProgressView()
                } else {
                    Button("Add") { Task { await add() } }
                        .disabled(!canAdd)
                }
            }
        }
        .alert(
            "Torrent Already Added",
            isPresented: Binding(get: { duplicateName != nil }, set: { if !$0 { duplicateName = nil; dismiss() } }),
            presenting: duplicateName
        ) { _ in
            Button("OK") {}
        } message: { name in
            Text("“\(name)” is already on the server.")
        }
    }

    @ViewBuilder
    private var fileSection: some View {
        Section("Torrent") {
            if let metainfo {
                LabeledContent("Name", value: metainfo.name)
                LabeledContent("Size", value: Format.bytes(metainfo.totalSize))
                LabeledContent("Files", value: metainfo.files.count.formatted())
                if metainfo.isPrivate {
                    LabeledContent("Private", value: String(localized: "Yes"))
                }
                if let comment = metainfo.comment, !comment.isEmpty {
                    LabeledContent("Comment", value: comment)
                }
            } else {
                Label(parseError ?? String(localized: "The file could not be read."), systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
            }
        }
    }

    private func filesSection(_ metainfo: TorrentMetainfo) -> some View {
        let tree = FileTreeNode.displayTree(of: metainfo.files)
        let files = Dictionary(metainfo.files.map { ($0.index, $0) }, uniquingKeysWith: { a, _ in a })
        return Section {
            OutlineGroup(tree, children: \.children) { node in
                FileRow(
                    node: node,
                    files: node.fileIndices.compactMap { index in
                        files[index].map { file in
                            var file = file
                            file.wanted = !unwanted.contains(index)
                            return file
                        }
                    },
                    showsProgress: false
                ) { wanted in
                    if wanted { unwanted.subtract(node.fileIndices) } else { unwanted.formUnion(node.fileIndices) }
                }
            }
        } header: {
            HStack {
                Text("Files")
                Spacer()
                Button("All") { unwanted.removeAll() }
                Button("None") { unwanted = Set(metainfo.files.map(\.index)) }
            }
            .buttonStyle(.borderless)
        } footer: {
            Text("\(metainfo.files.count - unwanted.count) of \(metainfo.files.count) files selected")
        }
    }

    private func selectedSize(of metainfo: TorrentMetainfo) -> Int64 {
        metainfo.files.filter { !unwanted.contains($0.index) }.reduce(0) { $0 + $1.length }
    }

    private func add() async {
        var request: TorrentAddRequest
        if isFile, let metainfoData {
            request = TorrentAddRequest(source: .metainfo(metainfoData))
            if !unwanted.isEmpty { request.filesUnwanted = unwanted.sorted() }
        } else {
            request = TorrentAddRequest(source: .link(trimmedLink))
        }
        request.downloadDir = destination
        request.paused = !startTorrent
        if priority != .normal { request.bandwidthPriority = priority.rawValue }

        isAdding = true
        error = nil
        defer { isAdding = false }
        do {
            let result = try await store.add(request)
            FolderHistory.remember(destination, for: profileID)
            if result.isDuplicate {
                duplicateName = result.torrent.name
            } else {
                dismiss()
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
