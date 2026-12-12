import SwiftUI

/// Lists saved connections. Tapping one connects to it.
struct ConnectionListView: View {
    /// `true` when shown as a sheet over the main view (adds a Done button).
    var isSheet = false

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var editing: EditRequest?
    @State private var pendingDeletion: ConnectionProfile?

    private struct EditRequest: Identifiable {
        var profile: ConnectionProfile
        var isNew: Bool
        var id: UUID { profile.id }
    }

    var body: some View {
        List {
            ForEach(model.profiles) { profile in
                Button {
                    model.connect(profile)
                    if isSheet { dismiss() }
                } label: {
                    ConnectionRow(profile: profile, isActive: profile.id == model.activeProfile?.id)
                }
                .tint(.primary)
                .swipeActions {
                    Button(role: .destructive) {
                        pendingDeletion = profile
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    Button {
                        editing = EditRequest(profile: profile, isNew: false)
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    .tint(.blue)
                }
                .contextMenu {
                    Button("Edit", systemImage: "pencil") {
                        editing = EditRequest(profile: profile, isNew: false)
                    }
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        pendingDeletion = profile
                    }
                }
            }
            .onMove { model.move(fromOffsets: $0, toOffset: $1) }
        }
        .overlay {
            if model.profiles.isEmpty {
                ContentUnavailableView {
                    Label("No Connections", systemImage: "server.rack")
                } description: {
                    Text("Add the address of a Transmission daemon to get started.")
                } actions: {
                    Button("Add Connection") { addConnection() }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle("Connections")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Connection", systemImage: "plus") { addConnection() }
            }
            if isSheet {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .sheet(item: $editing) { request in
            NavigationStack {
                ConnectionEditorView(profile: request.profile, isNew: request.isNew)
            }
        }
        .confirmationDialog(
            "Delete “\(pendingDeletion?.displayName ?? "")”?",
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            titleVisibility: .visible,
            presenting: pendingDeletion
        ) { profile in
            Button("Delete Connection", role: .destructive) { model.delete(profile) }
        } message: { _ in
            Text("This removes the saved connection and its password from this device. Torrents on the server are not affected.")
        }
    }

    private func addConnection() {
        editing = EditRequest(profile: ConnectionProfile(), isNew: true)
    }
}

private struct ConnectionRow: View {
    let profile: ConnectionProfile
    let isActive: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.displayName)
                    .font(.headline)
                Text(profile.address)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if isActive {
                Image(systemName: "checkmark")
                    .foregroundStyle(.tint)
                    .accessibilityLabel("Connected")
            }
        }
        .contentShape(.rect)
    }
}
