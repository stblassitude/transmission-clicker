import SwiftUI
import TransmissionKit

/// Changes where torrents' data lives, optionally moving the data.
struct SetLocationView: View {
    let store: TorrentStore
    let ids: Set<Int>
    let profileID: UUID

    @Environment(\.dismiss) private var dismiss
    @State private var location: String
    @State private var moveData = true
    @State private var isSaving = false
    @State private var error: String?

    init(store: TorrentStore, ids: Set<Int>, profileID: UUID) {
        self.store = store
        self.ids = ids
        self.profileID = profileID
        let current = ids.sorted().first.flatMap { store.torrent(id: $0)?.normalizedDownloadDir }
        _location = State(initialValue: current ?? store.session?.downloadDir ?? "")
    }

    var body: some View {
        Form {
            Section {
                FolderField(title: "New Location", path: $location, store: store, profileID: profileID)
                Toggle("Move Data to New Location", isOn: $moveData)
            } footer: {
                Text(moveData
                    ? "Transmission moves the downloaded files to the new folder."
                    : "Transmission looks for the files in the new folder; use this if you already moved them.")
            }
            if let error {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle(ids.count == 1 ? "Set Location" : "Set Location of \(ids.count) Torrents")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                if isSaving {
                    ProgressView()
                } else {
                    Button(moveData ? "Move" : "Set") { Task { await save() } }
                        .disabled(!location.hasPrefix("/"))
                }
            }
        }
    }

    private func save() async {
        isSaving = true
        error = nil
        defer { isSaving = false }
        do {
            try await store.setLocation(ids, location: location, moveData: moveData)
            FolderHistory.remember(location, for: profileID)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
