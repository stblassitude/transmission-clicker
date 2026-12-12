import SwiftUI

/// Actions that open dialogs, provided by `MainView` to menus and rows deeper in the hierarchy.
struct TorrentUIActions {
    var remove: (Set<Int>) -> Void = { _ in }
    var showProperties: (Set<Int>) -> Void = { _ in }
    var setLocation: (Set<Int>) -> Void = { _ in }
    var rename: (Int) -> Void = { _ in }
}

extension EnvironmentValues {
    @Entry var torrentUIActions = TorrentUIActions()
}
