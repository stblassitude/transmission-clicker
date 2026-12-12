import Foundation

/// Recently used download folders per connection (transgui's folder history).
enum FolderHistory {
    static let limit = 10

    private static func key(_ profileID: UUID) -> String { "folderHistory.\(profileID.uuidString)" }

    static func folders(for profileID: UUID) -> [String] {
        UserDefaults.standard.stringArray(forKey: key(profileID)) ?? []
    }

    static func remember(_ folder: String, for profileID: UUID) {
        let folder = folder.trimmingCharacters(in: .whitespaces)
        guard !folder.isEmpty else { return }
        var folders = Self.folders(for: profileID).filter { $0 != folder }
        folders.insert(folder, at: 0)
        UserDefaults.standard.set(Array(folders.prefix(limit)), forKey: key(profileID))
    }

    /// History first, then other known folders, without duplicates.
    static func suggestions(for profileID: UUID, known: [String]) -> [String] {
        var seen = Set<String>()
        return (folders(for: profileID) + known).filter { seen.insert($0).inserted }
    }
}
