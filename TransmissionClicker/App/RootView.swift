import SwiftUI
import TransmissionKit

/// Shows the torrents of the active connection, or the connection list when disconnected.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if let store = model.store, let profile = model.activeProfile {
                MainView(store: store, profile: profile)
                    .id(profile.id)
            } else {
                NavigationStack {
                    ConnectionListView()
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            // Polling stops in the background; iOS would suspend the app anyway.
            switch phase {
            case .active: model.store?.startPolling()
            case .background: model.store?.stopPolling()
            default: break
            }
        }
    }
}
