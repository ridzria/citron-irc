import Foundation

/// Splits bytes received from the socket into IRC lines.
///
/// Accepts CR LF or bare LF. Lines are decoded as UTF-8, falling back to
/// ISO Latin-1 for older clients and networks that send legacy encodings.
public struct IRCLineBuffer: Sendable {
    /// A partial line longer than this is discarded (protects memory).
    public static let maximumLineLength = 64 * 1024

    private var pending: [UInt8] = []

    public init() {}

    /// Adds received bytes and returns every complete, non-empty line.
    public mutating func append(_ bytes: some Sequence<UInt8>) -> [String] {
        pending.append(contentsOf: bytes)
        var lines: [String] = []
        var start = pending.startIndex
        while let newline = pending[start...].firstIndex(of: 0x0A) {
            var end = newline
            if end > start, pending[end - 1] == 0x0D { end -= 1 }
            if end > start {
                lines.append(Self.decode(pending[start..<end]))
            }
            start = newline + 1
        }
        pending.removeFirst(start - pending.startIndex)
        if pending.count > Self.maximumLineLength {
            pending.removeAll()
        }
        return lines
    }

    static func decode(_ bytes: ArraySlice<UInt8>) -> String {
        if let text = String(bytes: bytes, encoding: .utf8) { return text }
        if let text = String(bytes: bytes, encoding: .isoLatin1) { return text }
        return String(decoding: bytes, as: UTF8.self)
    }
}
