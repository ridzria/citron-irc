import Foundation

/// Lines the user typed, browsable with ↑ and ↓ like a terminal or mIRC.
public struct InputHistory: Sendable {
    public static let limit = 100

    public private(set) var entries: [String] = []
    private var position: Int?
    private var draft = ""

    public init() {}

    /// Records a submitted line and stops browsing.
    public mutating func add(_ line: String) {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        defer { position = nil; draft = "" }
        guard !trimmed.isEmpty else { return }
        if entries.last != line {
            entries.append(line)
        }
        if entries.count > Self.limit {
            entries.removeFirst(entries.count - Self.limit)
        }
    }

    /// ↑: the previous line, or nil at the oldest one. `current` is kept as a
    /// draft and comes back after ↓ past the newest line.
    public mutating func previous(current: String) -> String? {
        guard !entries.isEmpty else { return nil }
        if let position {
            guard position > 0 else { return nil }
            self.position = position - 1
        } else {
            draft = current
            position = entries.count - 1
        }
        return entries[self.position!]
    }

    /// ↓: the next line, the saved draft after the newest, or nil if not browsing.
    public mutating func next() -> String? {
        guard let position else { return nil }
        if position < entries.count - 1 {
            self.position = position + 1
            return entries[position + 1]
        }
        self.position = nil
        return draft
    }
}
