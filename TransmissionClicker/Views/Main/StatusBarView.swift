import SwiftUI
import TransmissionKit

/// Connection state, total speeds and free space, like transgui's status bar.
struct StatusBarView: View {
    let store: TorrentStore

    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        HStack(spacing: 14) {
            connectionIndicator
            Spacer(minLength: 0)
            if store.session?.altSpeedEnabled == true {
                Image(systemName: "tortoise.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Alternative speed limits on")
            }
            Label(Format.speed(store.stats?.downloadSpeed ?? 0), systemImage: "arrow.down")
                .accessibilityLabel("Download speed \(Format.speed(store.stats?.downloadSpeed ?? 0))")
            Label(Format.speed(store.stats?.uploadSpeed ?? 0), systemImage: "arrow.up")
                .accessibilityLabel("Upload speed \(Format.speed(store.stats?.uploadSpeed ?? 0))")
            if sizeClass == .regular, let free = store.freeSpace {
                Label("\(Format.bytes(free.sizeBytes)) free", systemImage: "internaldrive")
            }
        }
        .font(.caption)
        .monospacedDigit()
        .labelStyle(.titleAndIcon)
        .lineLimit(1)
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(.bar)
    }

    @ViewBuilder
    private var connectionIndicator: some View {
        switch store.state {
        case .idle, .connecting:
            Label("Connecting…", systemImage: "circle.dotted")
                .foregroundStyle(.secondary)
        case .connected:
            Label {
                Text(sizeClass == .regular ? "\(store.torrents.count) torrents" : "\(store.torrents.count)")
            } icon: {
                Image(systemName: "circle.fill").foregroundStyle(.green)
            }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .truncationMode(.tail)
        }
    }
}
