import SwiftUI
import TransmissionKit

/// transgui's torrent properties: name, speed limits, seeding limits, peers, priority and labels.
/// With several torrents selected, the values of the first are shown and changes apply to all.
struct TorrentPropertiesView: View {
    let store: TorrentStore
    let ids: Set<Int>

    @Environment(\.dismiss) private var dismiss
    @State private var original: TorrentDetails?
    @State private var draft: TorrentDetails?
    @State private var name = ""
    @State private var labelsText = ""
    @State private var loadError: String?
    @State private var saveError: String?
    @State private var isSaving = false

    private var firstID: Int? { ids.sorted().first }
    private var supportsLabels: Bool { (store.session?.rpcVersion ?? 0) >= 16 }

    var body: some View {
        Group {
            if let draft = Binding($draft) {
                form(draft)
            } else if let loadError {
                ContentUnavailableView("Cannot Load Properties", systemImage: "exclamationmark.triangle", description: Text(loadError))
            } else {
                ProgressView()
            }
        }
        .navigationTitle(ids.count == 1 ? "Properties" : "Properties of \(ids.count) Torrents")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                if isSaving {
                    ProgressView()
                } else {
                    Button("Save") { Task { await save() } }
                        .disabled(draft == nil)
                }
            }
        }
        .task {
            guard let firstID else { return }
            do {
                let details = try await store.client.torrentDetails(id: firstID)
                original = details
                draft = details
                labelsText = details?.labels.joined(separator: ", ") ?? ""
                name = store.torrent(id: firstID)?.name ?? ""
                if details == nil { loadError = String(localized: "The torrent no longer exists.") }
            } catch {
                loadError = error.localizedDescription
            }
        }
    }

    private func form(_ draft: Binding<TorrentDetails>) -> some View {
        Form {
            if ids.count == 1 {
                Section("Name") {
                    TextField("Name", text: $name)
                        .autocorrectionDisabled()
                }
            }

            Section("Bandwidth") {
                Toggle("Limit Download Speed", isOn: draft.downloadLimited)
                if draft.wrappedValue.downloadLimited {
                    SpeedField(title: "Download Limit", value: draft.downloadLimit)
                }
                Toggle("Limit Upload Speed", isOn: draft.uploadLimited)
                if draft.wrappedValue.uploadLimited {
                    SpeedField(title: "Upload Limit", value: draft.uploadLimit)
                }
                Toggle("Honor Global Limits", isOn: draft.honorsSessionLimits)
                Picker("Priority", selection: draft.bandwidthPriority) {
                    ForEach(Priority.allCases.reversed(), id: \.self) { Text($0.title).tag($0) }
                }
            }

            Section("Seeding") {
                Picker("Stop at Ratio", selection: draft.seedRatioMode) {
                    ForEach(LimitMode.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if draft.wrappedValue.seedRatioMode == .single {
                    LabeledContent("Ratio") {
                        TextField("Ratio", value: draft.seedRatioLimit, format: .number.precision(.fractionLength(0...2)))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                }
                Picker("Stop When Inactive", selection: draft.seedIdleMode) {
                    ForEach(LimitMode.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if draft.wrappedValue.seedIdleMode == .single {
                    LabeledContent("Minutes") {
                        TextField("Minutes", value: draft.seedIdleLimit, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }

            Section("Peers") {
                LabeledContent("Maximum Peers") {
                    TextField("Peers", value: draft.peerLimit, format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                }
            }

            if supportsLabels {
                Section {
                    TextField("Labels", text: $labelsText, prompt: Text("linux, iso"))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Labels")
                } footer: {
                    Text("Separate labels with commas.")
                }
            }

            if let saveError {
                Section {
                    Label(saveError, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
        }
    }

    private var parsedLabels: [String] {
        labelsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private func save() async {
        guard let original, let draft else { return }
        var update = TorrentSettingsUpdate()
        func diff<T: Equatable>(_ keyPath: KeyPath<TorrentDetails, T>) -> T? {
            // With several torrents, send everything so they all end up with the shown values.
            ids.count > 1 || original[keyPath: keyPath] != draft[keyPath: keyPath] ? draft[keyPath: keyPath] : nil
        }
        update.downloadLimited = diff(\.downloadLimited)
        update.downloadLimit = diff(\.downloadLimit)
        update.uploadLimited = diff(\.uploadLimited)
        update.uploadLimit = diff(\.uploadLimit)
        update.honorsSessionLimits = diff(\.honorsSessionLimits)
        update.bandwidthPriority = diff(\.bandwidthPriority)
        update.seedRatioMode = diff(\.seedRatioMode)
        update.seedRatioLimit = diff(\.seedRatioLimit)
        update.seedIdleMode = diff(\.seedIdleMode)
        update.seedIdleLimit = diff(\.seedIdleLimit)
        update.peerLimit = diff(\.peerLimit)
        if supportsLabels, ids.count > 1 || parsedLabels != original.labels {
            update.labels = parsedLabels
        }

        isSaving = true
        saveError = nil
        defer { isSaving = false }
        do {
            if update != TorrentSettingsUpdate() {
                try await store.update(ids, settings: update)
            }
            let newName = name.trimmingCharacters(in: .whitespaces)
            if ids.count == 1, let id = firstID, !newName.isEmpty, newName != store.torrent(id: id)?.name {
                try await store.rename(id, to: newName)
            }
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }
}

/// A speed limit in kB/s.
struct SpeedField: View {
    let title: LocalizedStringKey
    @Binding var value: Int

    var body: some View {
        LabeledContent(title) {
            HStack {
                TextField(title, value: $value, format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                Text("kB/s")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
