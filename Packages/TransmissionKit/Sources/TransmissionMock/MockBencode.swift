import Foundation

/// Minimal bencode reader for the mock, independent of TransmissionKit's parser on purpose.
enum MockBencode {
    indirect enum Value {
        case int(Int64)
        case bytes([UInt8])
        case list([Value])
        case dict([String: Value])

        var string: String? {
            if case .bytes(let b) = self { return String(decoding: b, as: UTF8.self) }
            return nil
        }
        var int: Int64? {
            if case .int(let i) = self { return i }
            return nil
        }
        subscript(key: String) -> Value? {
            if case .dict(let d) = self { return d[key] }
            return nil
        }
    }

    static func decode(_ data: Data) -> Value? {
        let bytes = [UInt8](data)
        var i = 0
        return value(bytes, &i, depth: 0)
    }

    private static func value(_ b: [UInt8], _ i: inout Int, depth: Int) -> Value? {
        guard i < b.count, depth < 64 else { return nil }
        switch b[i] {
        case UInt8(ascii: "i"):
            i += 1
            guard let n = number(b, &i, until: UInt8(ascii: "e")) else { return nil }
            return .int(n)
        case UInt8(ascii: "l"):
            i += 1
            var items: [Value] = []
            while i < b.count, b[i] != UInt8(ascii: "e") {
                guard let v = value(b, &i, depth: depth + 1) else { return nil }
                items.append(v)
            }
            i += 1
            return .list(items)
        case UInt8(ascii: "d"):
            i += 1
            var dict: [String: Value] = [:]
            while i < b.count, b[i] != UInt8(ascii: "e") {
                guard let key = value(b, &i, depth: depth + 1)?.string,
                      let v = value(b, &i, depth: depth + 1) else { return nil }
                dict[key] = v
            }
            i += 1
            return .dict(dict)
        default:
            guard let length = number(b, &i, until: UInt8(ascii: ":")), length >= 0, i + Int(length) <= b.count else { return nil }
            defer { i += Int(length) }
            return .bytes(Array(b[i..<(i + Int(length))]))
        }
    }

    private static func number(_ b: [UInt8], _ i: inout Int, until end: UInt8) -> Int64? {
        let start = i
        while i < b.count, b[i] != end { i += 1 }
        guard i < b.count else { return nil }
        defer { i += 1 }
        return Int64(String(decoding: b[start..<i], as: UTF8.self))
    }
}
