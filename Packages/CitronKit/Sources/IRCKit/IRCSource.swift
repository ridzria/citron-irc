/// The source (prefix) of an IRC message: `nick!user@host`, or a server name.
public struct IRCSource: Sendable, Hashable {
    /// The source exactly as it appeared on the wire.
    public let raw: String
    /// Nickname, or the server name for server-originated messages.
    public let nick: String
    /// Username (ident), if present.
    public let user: String?
    /// Hostname, if present.
    public let host: String?

    public init(_ raw: String) {
        self.raw = raw
        var nickPart = Substring(raw)
        var userPart: Substring?
        var hostPart: Substring?
        if let at = nickPart.firstIndex(of: "@") {
            hostPart = nickPart[nickPart.index(after: at)...]
            nickPart = nickPart[..<at]
        }
        if let bang = nickPart.firstIndex(of: "!") {
            userPart = nickPart[nickPart.index(after: bang)...]
            nickPart = nickPart[..<bang]
        }
        self.nick = String(nickPart)
        self.user = userPart.map(String.init)
        self.host = hostPart.map(String.init)
    }

    /// True when the source looks like a server name rather than a user.
    public var isServer: Bool {
        user == nil && host == nil && nick.contains(".")
    }
}
