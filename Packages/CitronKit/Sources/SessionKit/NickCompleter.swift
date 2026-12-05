/// Tab completion for nicknames and channel names, mIRC-style: Tab completes
/// the word before the cursor; pressing Tab again cycles through matches.
/// At the start of a line a nickname gets ": " after it.
public struct NickCompleter: Sendable {
    private var matches: [String] = []
    private var index = 0
    private var base = ""
    private var lastResult: String?

    public init() {}

    /// - Parameters:
    ///   - text: Current input (completion applies to its last word).
    ///   - candidates: Nicknames and channel names to choose from.
    /// - Returns: The new input text, or nil if nothing matches.
    public mutating func complete(_ text: String, candidates: [String]) -> String? {
        if let lastResult, text == lastResult, matches.count > 1 {
            index = (index + 1) % matches.count
            return remember(result(for: matches[index]))
        }

        let wordStart = text.lastIndex(of: " ").map { text.index(after: $0) } ?? text.startIndex
        let word = String(text[wordStart...])
        guard !word.isEmpty else { return nil }
        base = String(text[..<wordStart])
        let folded = IRCCase.fold(word)
        matches = candidates
            .filter { IRCCase.fold($0).hasPrefix(folded) }
            .sorted { IRCCase.fold($0) < IRCCase.fold($1) }
        guard !matches.isEmpty else {
            lastResult = nil
            return nil
        }
        index = 0
        return remember(result(for: matches[0]))
    }

    /// Call when the user types something else, so the next Tab starts fresh.
    public mutating func reset() {
        lastResult = nil
        matches = []
    }

    private func result(for match: String) -> String {
        let isChannel = match.first == "#" || match.first == "&"
        let suffix = base.isEmpty && !isChannel ? ": " : " "
        return base + match + suffix
    }

    private mutating func remember(_ text: String) -> String {
        lastResult = text
        return text
    }
}
