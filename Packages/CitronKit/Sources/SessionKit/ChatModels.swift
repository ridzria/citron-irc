import Foundation
import IRCKit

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
    /// A date line or the "earlier messages from your logs" line: shown
    /// centred across the window, never logged.
    public let isDivider: Bool

    /// Public so the app can build sample lines (e.g. the theme preview).
    public init(
        id: Int,
        date: Date,
        kind: Kind,
        nick: String?,
        text: String,
        isSelf: Bool = false,
        isHighlight: Bool = false,
        isDivider: Bool = false
    ) {
        self.id = id
        self.date = date
        self.kind = kind
        self.nick = nick
        self.text = text
        self.isSelf = isSelf
        self.isHighlight = isHighlight
        self.isDivider = isDivider
    }
}

/// A member of a channel with their status prefix (e.g. `@` for operator).
public struct ChatMember: Identifiable, Sendable, Hashable {
    public var nick: String
    /// Status symbols, highest first, e.g. `"@+"`. Empty for regular users.
    public var prefix: String
    /// Marked away (IRCv3 away-notify, or a WHO reply).
    public var isAway = false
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
    /// Channel modes (from 324 and MODE): flags like "n", "s", "t", plus the
    /// key (+k) and member limit (+l).
    public internal(set) var modes = ChannelModes()

    init(id: String, name: String, kind: Kind) {
        self.id = id
        self.name = name
        self.kind = kind
    }
}

/// A message that mentions us or was sent to us privately (for notifications).
/// Something worth a notification or a sound (Settings → Notifications → Events).
public struct ChatEvent: Sendable, Equatable {
    public enum Kind: String, Sendable, CaseIterable, Codable {
        case highlight, newPrivateMessage, privateMessage, privateNotice
        case channelMessage, channelNotice, kicked, invited, loggedIn, disconnected
    }

    public let kind: Kind
    /// Where it happened (for kicked/invited: the channel's name in `bufferName`).
    public let bufferID: String
    public let bufferName: String
    public let nick: String?
    public let text: String
    public let date: Date

    public init(kind: Kind, bufferID: String, bufferName: String, nick: String?, text: String, date: Date) {
        self.kind = kind
        self.bufferID = bufferID
        self.bufferName = bufferName
        self.nick = nick
        self.text = text
        self.date = date
    }
}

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

/// A channel's settable modes, as shown in the Mode… dialog.
public struct ChannelModes: Sendable, Hashable {
    /// Modes without a parameter, e.g. ["n", "s", "t"].
    public var flags: Set<Character> = []
    /// +k
    public var key: String?
    /// +l
    public var limit: Int?

    public init(flags: Set<Character> = [], key: String? = nil, limit: Int? = nil) {
        self.flags = flags
        self.key = key
        self.limit = limit
    }

    /// "+nst" (with "k"/"l" letters when set), or "" for none.
    public var summary: String {
        var letters = flags.sorted().map(String.init).joined()
        if key != nil { letters += "k" }
        if limit != nil { letters += "l" }
        return letters.isEmpty ? "" : "+" + letters
    }

    /// The MODE message that turns `self` into `desired`, or nil if nothing changes.
    public func change(to desired: ChannelModes, channel: String) -> IRCMessage? {
        var plus = "", minus = ""
        var plusArgs: [String] = [], minusArgs: [String] = []
        for flag in desired.flags.subtracting(flags).sorted() { plus.append(flag) }
        for flag in flags.subtracting(desired.flags).sorted() { minus.append(flag) }
        if desired.key != key {
            if let old = key { minus.append("k"); minusArgs.append(old) }
            if let new = desired.key, !new.isEmpty { plus.append("k"); plusArgs.append(new) }
        }
        if desired.limit != limit {
            if let new = desired.limit, new > 0 {
                plus.append("l"); plusArgs.append(String(new))
            } else if limit != nil {
                minus.append("l")
            }
        }
        var modeString = ""
        if !plus.isEmpty { modeString += "+" + plus }
        if !minus.isEmpty { modeString += "-" + minus }
        guard !modeString.isEmpty else { return nil }
        return IRCMessage(command: "MODE", params: [channel, modeString] + plusArgs + minusArgs)
    }
}

/// A window's unread and mention counts, saved when Citron quits and put
/// back on the next launch.
public struct UnreadCounts: Codable, Equatable, Sendable {
    public var unread: Int
    public var highlights: Int

    public init(unread: Int, highlights: Int) {
        self.unread = unread
        self.highlights = highlights
    }
}
