/// IRC case-insensitive comparison (RFC 1459 casemapping: `[]\~` are the
/// uppercase of `{}|^`). Used for buffer and member IDs.
public enum IRCCase {
    public static func fold(_ name: String) -> String {
        String(name.lowercased().map { character -> Character in
            switch character {
            case "[": "{"
            case "]": "}"
            case "\\": "|"
            case "~": "^"
            default: character
            }
        })
    }
}
