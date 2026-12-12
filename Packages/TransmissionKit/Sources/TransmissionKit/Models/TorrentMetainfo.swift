import CryptoKit
import Foundation

/// The contents of a .torrent file, parsed locally so the user can pick files before adding it.
public struct TorrentMetainfo: Sendable, Hashable {
    public var name: String
    /// Files in metainfo order; `index` matches the daemon's file indices.
    public var files: [TorrentFile]
    public var pieceLength: Int64
    /// Hex SHA-1 of the bencoded `info` dictionary (BitTorrent v1 info hash).
    public var infoHash: String
    public var isPrivate: Bool
    public var comment: String?
    public var createdBy: String?
    public var creationDate: Date?
    public var trackers: [String]

    public var totalSize: Int64 { files.reduce(0) { $0 + $1.length } }

    public enum ParseError: Error, Equatable, LocalizedError {
        case invalidBencode(offset: Int)
        case missingInfo
        case missingName

        public var errorDescription: String? {
            switch self {
            case .invalidBencode(let offset): "The file is not a valid torrent (invalid data at byte \(offset))."
            case .missingInfo: "The file is not a valid torrent (no info dictionary)."
            case .missingName: "The torrent has no name."
            }
        }
    }

    public init(data: Data) throws {
        var parser = BencodeParser(bytes: [UInt8](data))
        let root = try parser.parseValue()
        guard case .dictionary(let top) = root,
              let infoValue = top["info"], case .dictionary(let info) = infoValue,
              let infoRange = parser.infoRange
        else { throw ParseError.missingInfo }

        guard let name = (info["name.utf-8"] ?? info["name"])?.string else { throw ParseError.missingName }
        self.name = name
        pieceLength = info["piece length"]?.integer ?? 0
        isPrivate = info["private"]?.integer == 1
        infoHash = Insecure.SHA1.hash(data: Data(parser.bytes[infoRange]))
            .map { String(format: "%02x", $0) }.joined()

        if case .list(let list)? = info["files"] {
            files = list.enumerated().compactMap { index, entry in
                guard case .dictionary(let file) = entry,
                      case .list(let pathParts)? = file["path.utf-8"] ?? file["path"]
                else { return nil }
                let path = ([name] + pathParts.compactMap(\.string)).joined(separator: "/")
                return TorrentFile(index: index, name: path, length: file["length"]?.integer ?? 0)
            }
        } else {
            files = [TorrentFile(index: 0, name: name, length: info["length"]?.integer ?? 0)]
        }

        comment = top["comment"]?.string
        createdBy = top["created by"]?.string
        creationDate = top["creation date"]?.integer.map { Date(timeIntervalSince1970: TimeInterval($0)) }
        var trackers: [String] = []
        if case .list(let tiers)? = top["announce-list"] {
            for case .list(let urls) in tiers {
                trackers += urls.compactMap(\.string)
            }
        }
        if trackers.isEmpty, let announce = top["announce"]?.string {
            trackers = [announce]
        }
        self.trackers = trackers
    }

    public var magnetLink: String {
        var components = URLComponents()
        components.scheme = "magnet"
        components.queryItems = [URLQueryItem(name: "xt", value: "urn:btih:\(infoHash)"), URLQueryItem(name: "dn", value: name)]
            + trackers.map { URLQueryItem(name: "tr", value: $0) }
        return components.string ?? ""
    }
}

// MARK: - Bencode

enum BencodeValue: Hashable, Sendable {
    case integer(Int64)
    case bytes([UInt8])
    case list([BencodeValue])
    case dictionary([String: BencodeValue])

    var string: String? {
        guard case .bytes(let bytes) = self else { return nil }
        return String(bytes: bytes, encoding: .utf8) ?? String(bytes: bytes, encoding: .isoLatin1)
    }

    var integer: Int64? {
        guard case .integer(let value) = self else { return nil }
        return value
    }
}

struct BencodeParser {
    let bytes: [UInt8]
    private(set) var position = 0
    /// Byte range of the top-level `info` value, needed for the info hash.
    private(set) var infoRange: Range<Int>?
    private var depth = 0

    init(bytes: [UInt8]) {
        self.bytes = bytes
    }

    mutating func parseValue() throws -> BencodeValue {
        guard position < bytes.count, depth < 64 else { throw TorrentMetainfo.ParseError.invalidBencode(offset: position) }
        switch bytes[position] {
        case UInt8(ascii: "i"):
            position += 1
            let value = try parseInteger(until: UInt8(ascii: "e"))
            return .integer(value)
        case UInt8(ascii: "l"):
            position += 1
            depth += 1
            defer { depth -= 1 }
            var list: [BencodeValue] = []
            while try peek() != UInt8(ascii: "e") {
                list.append(try parseValue())
            }
            position += 1
            return .list(list)
        case UInt8(ascii: "d"):
            position += 1
            depth += 1
            defer { depth -= 1 }
            var dictionary: [String: BencodeValue] = [:]
            while try peek() != UInt8(ascii: "e") {
                guard case .bytes(let keyBytes) = try parseValue() else {
                    throw TorrentMetainfo.ParseError.invalidBencode(offset: position)
                }
                let key = String(decoding: keyBytes, as: UTF8.self)
                let start = position
                dictionary[key] = try parseValue()
                if depth == 1, key == "info" { infoRange = start..<position }
            }
            position += 1
            return .dictionary(dictionary)
        case UInt8(ascii: "0")...UInt8(ascii: "9"):
            let length = try parseInteger(until: UInt8(ascii: ":"))
            guard length >= 0, position + Int(length) <= bytes.count else {
                throw TorrentMetainfo.ParseError.invalidBencode(offset: position)
            }
            let value = Array(bytes[position..<(position + Int(length))])
            position += Int(length)
            return .bytes(value)
        default:
            throw TorrentMetainfo.ParseError.invalidBencode(offset: position)
        }
    }

    private func peek() throws -> UInt8 {
        guard position < bytes.count else { throw TorrentMetainfo.ParseError.invalidBencode(offset: position) }
        return bytes[position]
    }

    private mutating func parseInteger(until terminator: UInt8) throws -> Int64 {
        let start = position
        while position < bytes.count, bytes[position] != terminator { position += 1 }
        guard position < bytes.count, let value = Int64(String(decoding: bytes[start..<position], as: UTF8.self)) else {
            throw TorrentMetainfo.ParseError.invalidBencode(offset: start)
        }
        position += 1
        return value
    }
}
