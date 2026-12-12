import Foundation

/// A folder or file in the tree built from a torrent's flat file list.
public struct FileTreeNode: Identifiable, Hashable, Sendable {
    /// Full path, unique within the torrent.
    public var path: String
    public var name: String
    /// `nil` for files, the sorted children for folders.
    public var children: [FileTreeNode]?
    /// Indices of all files at or below this node.
    public var fileIndices: [Int]
    public var length: Int64
    public var bytesCompleted: Int64

    public var id: String { path }
    public var isFolder: Bool { children != nil }
    public var progress: Double { length > 0 ? Double(bytesCompleted) / Double(length) : 1 }

    /// Like ``tree(of:)``, but when everything lives in one top-level folder (the usual case for
    /// multi-file torrents) returns that folder's contents, so nothing starts out collapsed.
    public static func displayTree(of files: [TorrentFile]) -> [FileTreeNode] {
        let tree = tree(of: files)
        if tree.count == 1, let only = tree.first, let children = only.children {
            return children
        }
        return tree
    }

    /// Builds a tree from files whose names use `/` as separator. Folders come before files,
    /// both sorted by name.
    public static func tree(of files: [TorrentFile]) -> [FileTreeNode] {
        final class Builder {
            var name: String
            var path: String
            var folders: [String: Builder] = [:]
            var files: [FileTreeNode] = []
            init(name: String, path: String) {
                self.name = name
                self.path = path
            }

            func node() -> FileTreeNode {
                let children = folders.values.map { $0.node() }.sorted(by: Self.order)
                    + files.sorted(by: Self.order)
                return FileTreeNode(
                    path: path, name: name, children: children,
                    fileIndices: children.flatMap(\.fileIndices),
                    length: children.reduce(0) { $0 + $1.length },
                    bytesCompleted: children.reduce(0) { $0 + $1.bytesCompleted }
                )
            }

            static func order(_ a: FileTreeNode, _ b: FileTreeNode) -> Bool {
                a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
        }

        let root = Builder(name: "", path: "")
        for file in files {
            let components = file.name.split(separator: "/").map(String.init)
            var folder = root
            for component in components.dropLast() {
                let path = folder.path.isEmpty ? component : folder.path + "/" + component
                if let existing = folder.folders[component] {
                    folder = existing
                } else {
                    let child = Builder(name: component, path: path)
                    folder.folders[component] = child
                    folder = child
                }
            }
            folder.files.append(FileTreeNode(
                path: file.name, name: components.last ?? file.name, children: nil,
                fileIndices: [file.index], length: file.length, bytesCompleted: file.bytesCompleted
            ))
        }
        return root.node().children ?? []
    }
}
