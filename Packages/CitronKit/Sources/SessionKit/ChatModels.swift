import Foundation

/// One line shown in a buffer.
public struct ChatLine: Identifiable, Sendable, Hashable {
    /// Raw values are stored in the chat logs; don't rename them.
    public enum Kind: String, Sendable, Hashable {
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

    /// Public so the app can build sample lines (e.g. the theme preview).
    public init(
        id: Int,
        date: Date,
        kind: Kind,
        nick: String?,
        text: String,
        isSelf: Bool = false,
        isHighlight: Bool = false
    ) {
        self.id = id
        self.date = date
        self.kind = kind
        self.nick = nick
        self.text = text
        self.isSelf = isSelf
        self.isHighlight = isHighlight
    }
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
    public internal(set) var members: [String: ChatMember] = [:] {
        didSet { membersVersion &+= 1 }
    }
    /// Changes whenever `members` changes, so views can skip re-sorting.
    public private(set) var membersVersion = 0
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

/// One channel from the server's LIST reply.
public struct ChannelListing: Sendable, Hashable, Codable {
    public var name: String
    public var userCount: Int
    /// Raw topic (may contain mIRC formatting codes).
    public var topic: String

    public init(name: String, userCount: Int, topic: String) {
        self.name = name
        self.userCount = userCount
        self.topic = topic
    }
}

/// Progress of a /list download.
public struct ChannelListProgress: Sendable, Equatable {
    public internal(set) var isLoading = false
    public internal(set) var receivedCount = 0
    /// Goes up by one each time a list finishes; watch it to pick up `NetworkState.lastChannelList`.
    public internal(set) var completedCount = 0

    public init() {}
}

/// A line just added to a buffer (for saving to the logs).
public struct AppendedLine: Sendable, Equatable {
    public let bufferID: String
    public let bufferName: String
    public let bufferKind: ChatBuffer.Kind
    public let line: ChatLine
}
