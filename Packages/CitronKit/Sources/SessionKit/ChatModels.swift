import Foundation

/// One line shown in a buffer.
public struct ChatLine: Identifiable, Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        case message, action, notice
        case join, part, quit, kick, nick, topic, mode
        case info, error
    }

    public let id: Int
    public let date: Date
    public let kind: Kind
    /// Sender for `.message`, `.action` and `.notice`.
    public let nick: String?
    public let text: String
    public let isSelf: Bool
    public let isHighlight: Bool
}

/// A member of a channel with their status prefix (e.g. `@` for operator).
public struct ChatMember: Identifiable, Sendable, Hashable {
    public var nick: String
    /// Status symbols, highest first, e.g. `"@+"`. Empty for regular users.
    public var prefix: String
    public var id: String { IRCCase.fold(nick) }
}

/// The server window, a channel, or a private conversation (query).
public struct ChatBuffer: Identifiable, Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        case server, channel, query
    }

    /// Case-folded name; `NetworkState.serverBufferID` for the server window.
    public internal(set) var id: String
    public internal(set) var name: String
    public let kind: Kind
    public internal(set) var lines: [ChatLine] = []
    public internal(set) var topic: String?
    /// Keyed by case-folded nickname.
    public internal(set) var members: [String: ChatMember] = [:]
    /// True while we are in the channel.
    public internal(set) var isJoined = false
    public internal(set) var unreadCount = 0
    public internal(set) var highlightCount = 0
    /// True if Citron should rejoin this channel after reconnecting.
    var wantsJoin = false

    init(id: String, name: String, kind: Kind) {
        self.id = id
        self.name = name
        self.kind = kind
    }
}

/// A message that mentions us or was sent to us privately (for notifications).
public struct HighlightEvent: Sendable, Equatable {
    public let sequence: Int
    public let bufferID: String
    public let bufferName: String
    public let line: ChatLine
    public let isPrivate: Bool
}
