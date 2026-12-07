import Foundation
import IRCKit

/// Ignore list masks (`/ignore`, Server Properties → Ignores), like mIRC and
/// LimeChat: `nick`, `nick!user@host`, with `*` and `?` wildcards.
public enum IgnoreMask {
    /// "bob" → "bob!*@*", "*@bad.host" → "*!*@bad.host", "bob!*" → "bob!*@*".
    public static func normalize(_ mask: String) -> String {
        let trimmed = mask.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return "" }
        if trimmed.contains("!") {
            return trimmed.contains("@") ? trimmed : trimmed + "@*"
        }
        if trimmed.contains("@") {
            return "*!" + trimmed
        }
        return trimmed + "!*@*"
    }

    /// Does this mask match the sender? Case-insensitive (IRC case rules).
    public static func matches(_ mask: String, source: IRCSource) -> Bool {
        let pattern = normalize(mask)
        guard !pattern.isEmpty else { return false }
        let full = "\(source.nick)!\(source.user ?? "*")@\(source.host ?? "*")"
        return wildcard(IRCCase.fold(pattern), IRCCase.fold(full))
    }

    /// `*` = any run of characters, `?` = one character.
    static func wildcard(_ pattern: String, _ text: String) -> Bool {
        let p = Array(pattern), t = Array(text)
        var pi = 0, ti = 0
        var star = -1, mark = 0
        while ti < t.count {
            if pi < p.count, p[pi] == "?" || p[pi] == t[ti] {
                pi += 1; ti += 1
            } else if pi < p.count, p[pi] == "*" {
                star = pi; mark = ti; pi += 1
            } else if star >= 0 {
                pi = star + 1; mark += 1; ti = mark
            } else {
                return false
            }
        }
        while pi < p.count, p[pi] == "*" { pi += 1 }
        return pi == p.count
    }
}
