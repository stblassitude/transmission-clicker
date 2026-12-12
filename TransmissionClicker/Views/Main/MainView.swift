import SwiftUI
import TransmissionKit
import UniformTypeIdentifiers

/// Sidebar (filters) + torrent list, with a details panel below it on iPad and pushed details on iPhone.
struct MainView: View {
    let store: TorrentStore
    let profile: ConnectionProfile

    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var filter: SidebarFilter? = .status(.all)
    @State private var selection = Set<Int>()
    @State private var search = ""
    @State private var sortOrder = [TorrentSortKey.queue.comparator()]
    @State private var removal: RemovalRequest?
    @State private var showDetails = false
    @State private var listHeight: CGFloat = 800
    @State private var showConnections = false
    @State private var preferredCompactColumn = NavigationSplitViewColumn.detail
    @State private var sheet: MainSheet?
    @State private var showFileImporter = false
    @State private var importError: String?
    @State private var renaming: Int?
    @State private var newName = ""
    @AppStorage("listDetails") private var listDetailsStorage = ListDetail.encode(ListDetail.defaults)

    private var listDetails: [ListDetail] { ListDetail.decode(listDetailsStorage) }

    /// The details panel shows only in regular width and only while something is selected.
    private var detailsVisible: Bool {
        sizeClass == .regular && showDetails && !selection.isEmpty
    }

    /// On a Mac ("Designed for iPad"), the default search placement hides the detail column's
    /// whole navigation bar (title and toolbar), so put the field in a drawer below it there.
    private static let searchPlacement: SearchFieldPlacement =
        ProcessInfo.processInfo.isiOSAppOnMac ? .navigationBarDrawer(displayMode: .always) : .automatic

    /// Dialogs presented from the main view.
    enum MainSheet: Identifiable {
        case add(AddTorrentView.Source)
        case properties(Set<Int>)
        case location(Set<Int>)
        case settings
        case statistics

        var id: String {
            switch self {
            case .add(let source): "add-\(source.hashValue)"
            case .properties(let ids): "properties-\(ids.sorted())"
            case .location(let ids): "location-\(ids.sorted())"
            case .settings: "settings"
            case .statistics: "statistics"
            }
        }

        var prefersLargeSheet: Bool {
            switch self {
            case .add, .settings: true
            default: false
            }
        }
    }

    private var uiActions: TorrentUIActions {
        TorrentUIActions(
            remove: { requestRemoval($0) },
            showProperties: { ids in if !ids.isEmpty { sheet = .properties(ids) } },
            setLocation: { ids in if !ids.isEmpty { sheet = .location(ids) } },
            rename: { id in
                newName = store.torrent(id: id)?.name ?? ""
                renaming = id
            }
        )
    }

    private var visibleTorrents: [Torrent] {
        store.torrents.filtered(by: filter, search: search).sorted(using: sortOrder)
    }

    var body: some View {
        withSheets(withAlerts(splitView))
        .environment(\.torrentUIActions, uiActions)
        .sheet(isPresented: $showConnections) {
            NavigationStack {
                ConnectionListView(isSheet: true)
            }
        }
        #if DEBUG
        .task { await openDebugScreen() }
        #endif
        .onChange(of: store.torrents) {
            // Drop selected ids that no longer exist.
            let valid = selection.filter { store.torrent(id: $0) != nil }
            if valid != selection { selection = valid }
        }
        .onChange(of: selection) { old, new in
            // Selecting a torrent (by tap or keyboard) opens the details; nothing selected closes them.
            if new.isEmpty {
                showDetails = false
            } else if new != old {
                showDetails = true
            }
        }
    }

    private var splitView: some View {
        NavigationSplitView(preferredCompactColumn: $preferredCompactColumn) {
            SidebarView(store: store, profile: profile, selection: $filter, showConnections: $showConnections)
        } detail: {
            NavigationStack {
                TorrentListView(
                    store: store,
                    torrents: visibleTorrents,
                    selection: $selection,
                    details: listDetails,
                    detailsVisible: detailsVisible,
                    onRowTap: { showDetails = true }
                )
                .navigationTitle(filter?.title ?? profile.displayName)
                .navigationDestination(for: Int.self) { id in
                    TorrentDetailView(store: store, torrentID: id)
                }
                .searchable(text: $search, placement: Self.searchPlacement, prompt: "Filter by Name")
                .toolbar { toolbar }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    VStack(spacing: 0) {
                        if detailsVisible {
                            DetailPanel(availableHeight: listHeight) {
                                detailPanelContent
                            }
                        }
                        StatusBarView(store: store)
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
            }
        }
    }

    private func withAlerts(_ content: some View) -> some View {
        content
        .confirmationDialog(
            removal?.title ?? "",
            isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }),
            titleVisibility: .visible,
            presenting: removal
        ) { request in
            Button("Remove", role: .destructive) { remove(request, deleteData: false) }
            Button("Remove and Delete Data", role: .destructive) { remove(request, deleteData: true) }
        } message: { _ in
            Text("Downloaded data stays on the server unless you choose to delete it.")
        }
        .alert(
            "Action Failed",
            isPresented: Binding(get: { store.actionError != nil }, set: { if !$0 { store.actionError = nil } }),
            presenting: store.actionError
        ) { _ in
            Button("OK") {}
        } message: { message in
            Text(message)
        }
    }

    private func withSheets(_ content: some View) -> some View {
        content
        .sheet(item: $sheet) { sheet in
            NavigationStack {
                switch sheet {
                case .add(let source):
                    AddTorrentView(source: source, store: store, profileID: profile.id)
                case .properties(let ids):
                    TorrentPropertiesView(store: store, ids: ids)
                case .location(let ids):
                    SetLocationView(store: store, ids: ids, profileID: profile.id)
                case .settings:
                    SessionSettingsView(store: store)
                case .statistics:
                    StatisticsView(store: store)
                }
            }
            .environment(\.torrentUIActions, uiActions)
            .modifier(SheetSizing(large: sheet.prefersLargeSheet))
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.torrent], allowsMultipleSelection: false) { result in
            importTorrentFile(result)
        }
        .alert(
            "Cannot Open File",
            isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } }),
            presenting: importError
        ) { _ in
            Button("OK") {}
        } message: { message in
            Text(message)
        }
        .alert(
            "Rename Torrent",
            isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
            presenting: renaming
        ) { id in
            TextField("Name", text: $newName)
                .autocorrectionDisabled()
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                let name = newName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty, name != store.torrent(id: id)?.name else { return }
                Task {
                    do {
                        try await store.rename(id, to: name)
                    } catch {
                        store.actionError = error.localizedDescription
                    }
                }
            }
        } message: { _ in
            Text("This renames the torrent’s top-level file or folder on the server.")
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if sizeClass == .regular {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Start", systemImage: "play.fill") {
                    Task { await store.perform(.start, on: selection) }
                }
                .disabled(selection.isEmpty)
                Button("Stop", systemImage: "pause.fill") {
                    Task { await store.perform(.stop, on: selection) }
                }
                .disabled(selection.isEmpty)
                Button("Remove", systemImage: "trash") {
                    requestRemoval(selection)
                }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(selection.isEmpty)
            }
        } else {
            ToolbarItem(placement: .topBarLeading) {
                EditButton()
            }
        }
        ToolbarItem(placement: .primaryAction) {
            Menu("Add Torrent", systemImage: "plus") {
                Button("Add Link…", systemImage: "link") {
                    sheet = .add(.link(""))
                }
                .keyboardShortcut("u", modifiers: .command)
                Button("Add Torrent File…", systemImage: "doc") {
                    showFileImporter = true
                }
                .keyboardShortcut("o", modifiers: .command)
            }
        }
        ToolbarItem(placement: .primaryAction) {
            AlternateSpeedButton(store: store)
        }
        if sizeClass == .regular {
            ToolbarItem(placement: .primaryAction) {
                viewOptionsMenu
            }
        }
        ToolbarItem(placement: .primaryAction) {
            Menu("More", systemImage: "ellipsis") {
                if !selection.isEmpty {
                    Section(selection.count == 1 ? String(localized: "Selected Torrent") : String(localized: "\(selection.count) Selected Torrents")) {
                        TorrentActionsMenu(store: store, ids: selection)
                    }
                }
                Section {
                    Button("Start All", systemImage: "play.circle") {
                        Task { await store.performOnAll(.start) }
                    }
                    Button("Stop All", systemImage: "pause.circle") {
                        Task { await store.performOnAll(.stop) }
                    }
                    Button("Refresh", systemImage: "arrow.clockwise") {
                        Task { try? await store.refresh() }
                    }
                    .keyboardShortcut("r", modifiers: .command)
                }
                Section {
                    Button("Transmission Settings…", systemImage: "gearshape") {
                        sheet = .settings
                    }
                    .keyboardShortcut(",", modifiers: .command)
                    .disabled(store.session == nil)
                    Button("Statistics…", systemImage: "chart.bar") {
                        sheet = .statistics
                    }
                }
                if sizeClass == .compact {
                    sortMenu
                }
            }
        }
        if sizeClass == .regular {
            ToolbarItem(placement: .primaryAction) {
                Button(detailsVisible ? "Hide Details" : "Show Details", systemImage: "rectangle.bottomthird.inset.filled") {
                    showDetails = !detailsVisible
                }
                .keyboardShortcut("i", modifiers: [.command, .option])
                .disabled(selection.isEmpty)
            }
        }
    }

    private var sortMenu: some View {
        let current = TorrentSortKey(comparator: sortOrder.first)
        let order = sortOrder.first?.order ?? .forward
        return Menu("Sort By", systemImage: "arrow.up.arrow.down") {
            ForEach(TorrentSortKey.allCases) { key in
                Button {
                    sortOrder = [key.comparator(order: key == current ? (order == .forward ? .reverse : .forward) : key.defaultOrder)]
                } label: {
                    if key == current {
                        Label(key.title, systemImage: order == .forward ? "chevron.up" : "chevron.down")
                    } else {
                        Text(key.title)
                    }
                }
            }
        }
    }

    /// Sorting plus the choice of details shown in each row (transgui's column setup).
    private var viewOptionsMenu: some View {
        Menu("View Options", systemImage: "line.3.horizontal.decrease") {
            sortMenu
            Menu("Show Details", systemImage: "list.bullet.rectangle") {
                ForEach(ListDetail.allCases) { detail in
                    Toggle(detail.title, isOn: Binding(
                        get: { listDetails.contains(detail) },
                        set: { isOn in
                            var details = Set(listDetails)
                            if isOn { details.insert(detail) } else { details.remove(detail) }
                            listDetailsStorage = ListDetail.encode(ListDetail.allCases.filter(details.contains))
                        }
                    ))
                }
                Divider()
                Button("Restore Defaults") {
                    listDetailsStorage = ListDetail.encode(ListDetail.defaults)
                }
            }
        }
    }

    // MARK: - Adding torrent files

    private func importTorrentFile(_ result: Result<[URL], any Error>) {
        do {
            guard let url = try result.get().first else { return }
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            sheet = .add(.file(name: url.lastPathComponent, data: data))
        } catch {
            importError = error.localizedDescription
        }
    }

    // MARK: - Details panel

    @ViewBuilder
    private var detailPanelContent: some View {
        if selection.count == 1, let id = selection.first {
            TorrentDetailView(store: store, torrentID: id, embedded: true) {
                showDetails = false
            }
        } else {
            ContentUnavailableView(String(localized: "\(selection.count) Torrents Selected"), systemImage: "info.circle")
        }
    }

    #if DEBUG
    /// Opens a screen given as launch argument, for screenshots and UI tests, e.g.
    /// `-debugOpen files` (details tab for torrent 6, or the one given by `-debugSelect <id>`),
    /// `-debugOpen settings`, `-debugOpen add`.
    private func openDebugScreen() async {
        guard let target = UserDefaults.standard.string(forKey: "debugOpen") else { return }
        while store.torrents.isEmpty { try? await Task.sleep(for: .milliseconds(200)) }
        let id = UserDefaults.standard.integer(forKey: "debugSelect").nonZero ?? 6
        switch target {
        case "general", "trackers", "peers", "files", "pieces":
            UserDefaults.standard.set(target, forKey: "detailTab")
            selection = [id]
            showDetails = true
        case "add": sheet = .add(.link("magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567&dn=Example"))
        case "addFile":
            if let path = UserDefaults.standard.string(forKey: "debugFile"), let data = FileManager.default.contents(atPath: path) {
                sheet = .add(.file(name: (path as NSString).lastPathComponent, data: data))
            }
        case "properties": sheet = .properties([id])
        case "location": sheet = .location([id])
        case "settings": sheet = .settings
        case "statistics": sheet = .statistics
        default: break
        }
    }
    #endif

    // MARK: - Removal

    private struct RemovalRequest: Identifiable {
        let id = UUID()
        let ids: Set<Int>
        let title: String
    }

    private func requestRemoval(_ ids: Set<Int>) {
        guard !ids.isEmpty else { return }
        let title = if ids.count == 1, let name = store.torrent(id: ids.first!)?.name {
            String(localized: "Remove “\(name)”?")
        } else {
            String(localized: "Remove \(ids.count) Torrents?")
        }
        removal = RemovalRequest(ids: ids, title: title)
    }

    private func remove(_ request: RemovalRequest, deleteData: Bool) {
        selection.subtract(request.ids)
        Task { await store.remove(request.ids, deleteData: deleteData) }
    }
}

/// Toggles Transmission's alternative ("turtle") speed limits.
struct AlternateSpeedButton: View {
    let store: TorrentStore

    var body: some View {
        let enabled = store.session?.altSpeedEnabled ?? false
        Button {
            Task { await store.setAlternateSpeedEnabled(!enabled) }
        } label: {
            Label(
                enabled ? "Turn Off Alternative Speed Limits" : "Turn On Alternative Speed Limits",
                systemImage: enabled ? "tortoise.fill" : "tortoise"
            )
        }
        .tint(enabled ? .orange : nil)
        .disabled(store.session == nil)
        .keyboardShortcut("t", modifiers: [.command, .shift])
    }
}

extension UTType {
    /// BitTorrent metainfo files, declared in the app's Info.plist.
    static let torrent = UTType(importedAs: "org.bittorrent.torrent")
}

/// Page-sized sheets for long forms, form-sized ones otherwise.
private struct SheetSizing: ViewModifier {
    let large: Bool

    func body(content: Content) -> some View {
        if large {
            content.presentationSizing(.page)
        } else {
            content.presentationSizing(.form)
        }
    }
}

#if DEBUG
private extension Int {
    var nonZero: Int? { self == 0 ? nil : self }
}
#endif
