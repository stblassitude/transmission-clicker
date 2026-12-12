import Foundation

extension KeyedDecodingContainer {
    /// Decodes `key` if present, otherwise returns `defaultValue`.
    /// Transmission only returns the fields that were requested and older daemons lack newer
    /// fields, so almost every field of the models is decoded leniently.
    func decode<T: Decodable>(_ key: Key, default defaultValue: @autoclosure () -> T) throws -> T {
        try decodeIfPresent(T.self, forKey: key) ?? defaultValue()
    }

    /// Decodes a UNIX timestamp in seconds; `0` (Transmission's "never") becomes `nil`.
    func decodeTimestamp(_ key: Key) throws -> Date? {
        guard let seconds = try decodeIfPresent(Double.self, forKey: key), seconds > 0 else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }
}
