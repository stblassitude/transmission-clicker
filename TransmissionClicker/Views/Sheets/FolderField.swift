import SwiftUI
import TransmissionKit

/// A remote folder path with suggestions (history and folders in use) and the free space there.
struct FolderField: View {
    let title: LocalizedStringKey
    @Binding var path: String
    let store: TorrentStore
    let profileID: UUID

    @State private var freeSpace: FreeSpace?
    @State private var freeSpaceError = false

    var body: some View {
        HStack {
            TextField(title, text: $path, prompt: Text("/path/on/server"))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Menu("Recent Folders", systemImage: "clock.arrow.circlepath") {
                ForEach(FolderHistory.suggestions(for: profileID, known: store.knownFolders), id: \.self) { folder in
                    Button(folder) { path = folder }
                }
            }
            .labelStyle(.iconOnly)
        }
        .task(id: path) {
            // Debounce typing, then ask the daemon how much space is left there.
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, path.hasPrefix("/") else {
                freeSpace = nil
                return
            }
            do {
                freeSpace = try await store.freeSpace(at: path)
                freeSpaceError = false
            } catch {
                freeSpace = nil
                freeSpaceError = true
            }
        }
        if let freeSpace {
            LabeledContent("Free Space", value: Format.bytes(freeSpace.sizeBytes))
                .monospacedDigit()
        } else if freeSpaceError {
            LabeledContent("Free Space", value: String(localized: "Unknown"))
        }
    }
}
