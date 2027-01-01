import Foundation
import IRCKit

/// Everything the app shows for one network: the server window, channels,
/// queries, members, topics and unread counts.
///
/// A pure value type: feed it every `SessionEvent` with `apply(_:)`.
public struct NetworkState: Sendable {
    public static let serverBufferID = "*"
    public static let maximumLinesPerBuffer = 5_000

    /// Server window first, then channels and queries in the order they appeared.
    public private(set) var buffers: [ChatBuffer]
    public private(set) var nickname: String
    /// Settings → Notifications → highlight words: highlighted like your nickname.
    public var highlightWords: [String] = []
    /// Server Properties → Ignores (`/ignore`): their messages are hidden.
    public var ignoreMasks: [String] = []
    public private(set) var networkName: String
    public private(set) var enabledCapabilities: Set<String> = []
    /// The most recent line that mentions us or is a private message to us.
    /// Compare `sequence` before and after `apply(_:)` to notice new ones.
    public private(set) var lastHighlight: HighlightEvent?
    /// Channel list download (LIST): progress, and the last complete result.
    public private(set) var channelListProgress = ChannelListProgress()
    public private(set) var lastChannelList: [ChannelListing] = []
    private var collectingChannelList: [ChannelListing] = []
    /// Lines added since the last `drainAppendedLines()` (restored history excluded).
    private var appendedLines: [AppendedLine] = []
    /// Events since the last `drainEvents()` (notifications and sounds).
    private var pendingEvents: [ChatEvent] = []
    /// Channels whose WHO reply Citron asked for itself (for away status):
    /// those replies update the member list without filling the server window.
    private var silentWho: Set<String> = []

    /// The buffer the user is looking at. Its unread counts stay at zero.
    public var activeBufferID: String? {
        didSet {
            if let active = index(of: activeBufferID) {
                buffers[active].unreadCount = 0
                buffers[active].highlightCount = 0
            }
        }
    }

    // ISUPPORT (005) values, with common defaults.
    private var prefixModes: [Character] = ["o", "v"]
    private var prefixSymbols: [Character] = ["@", "+"]
    private var channelTypes: Set<Character> = ["#", "&"]
    private var modesWithParameter: Set<Character> = ["b", "e", "I", "k"]
    private var modesWithParameterWhenSet: Set<Character> = ["l"]
    private var nextLineID = 0
    /// Saved counts waiting for their window to be created (see `restoreUnread`).
    private var pendingUnread: [String: UnreadCounts] = [:]
    /// Set once a refusal (465) has been explained, so the ERROR that follows
    /// doesn't add a second, vaguer explanation. Reset on each new attempt.
    private var refusalExplained = false
    /// Calendar (with its time zone) and locale for the date lines. Tests fix them.
    public var dividerCalendar: Calendar = .current
    public var dividerLocale: Locale = .current

    public init(networkName: String, nickname: String) {
        self.networkName = networkName
        self.nickname = nickname
        self.buffers = [ChatBuffer(id: Self.serverBufferID, name: networkName, kind: .server)]
    }

    // MARK: - Reading

    /// Server window, then channels A–Z, then queries A–Z.
    public var sortedBuffers: [ChatBuffer] {
        let byName: (ChatBuffer, ChatBuffer) -> Bool = { $0.id < $1.id }
        return [buffers[0]]
            + buffers.filter { $0.kind == .channel }.sorted(by: byName)
            + buffers.filter { $0.kind == .query }.sorted(by: byName)
    }

    public func buffer(id: String?) -> ChatBuffer? {
        index(of: id).map { buffers[$0] }
    }

    /// Members sorted by rank (operators first), then name.
    public func sortedMembers(in bufferID: String?) -> [ChatMember] {
        guard let buffer = buffer(id: bufferID) else { return [] }
        return buffer.members.values.sorted { lhs, rhs in
            (rank(of: lhs), lhs.id) < (rank(of: rhs), rhs.id)
        }
    }

    /// Channels to JOIN again after reconnecting.
    public var channelsToRejoin: [String] {
        buffers.filter { $0.kind == .channel && $0.wantsJoin }.map(\.name)
    }

    public func isChannelName(_ name: some StringProtocol) -> Bool {
        name.first.map { channelTypes.contains($0) } ?? false
    }

    // MARK: - Changing

    /// Opens (or finds) a private conversation and returns its buffer ID.
    @discardableResult
    public mutating func openQuery(_ nick: String) -> String {
        let index = queryIndex(nick, create: true) ?? 0
        return buffers[index].id
    }

    /// Lines added since the last call, for saving to the logs.
    /// Citron is about to send `WHO #channel` to learn who's away.
    public mutating func expectSilentWho(_ channel: String) {
        silentWho.insert(IRCCase.fold(channel))
    }

    public mutating func drainEvents() -> [ChatEvent] {
        defer { pendingEvents.removeAll(keepingCapacity: true) }
        return pendingEvents
    }

    public mutating func drainAppendedLines() -> [AppendedLine] {
        defer { appendedLines.removeAll(keepingCapacity: true) }
        return appendedLines
    }

    /// Adds a channel to the sidebar without joining it (LimeChat-style saved
    /// channels). Does nothing if the channel is already listed.
    public mutating func addChannel(_ name: String) {
        guard isChannelName(name) else { return }
        _ = channelIndex(name, create: true)
    }

    /// Keeps a channel open but doesn't rejoin it after a reconnect (the user
    /// unticked "Join" for it in Server Properties).
    public mutating func stopRejoining(_ name: String) {
        guard let index = index(of: IRCCase.fold(name)) else { return }
        buffers[index].wantsJoin = false
    }

    /// Puts saved lines into a buffer that has none yet (on launch), followed
    /// by a separator. Creates the buffer (not joined) if needed. Restored
    /// lines don't count as unread and aren't reported for logging.
    public mutating func restoreHistory(bufferName: String, isChannel: Bool, lines: [ChatLine]) {
        guard !lines.isEmpty,
              let index = isChannel ? channelIndex(bufferName, create: true) : queryIndex(bufferName, create: true),
              buffers[index].lines.isEmpty else { return }
        for (offset, line) in lines.suffix(Self.maximumLinesPerBuffer - 1).enumerated() {
            // A date line before the oldest line, and wherever the day changes.
            insertDayDividerIfNeeded(at: index, before: line.date, always: offset == 0)
            nextLineID += 1
            buffers[index].lines.append(ChatLine(
                id: nextLineID, date: line.date, kind: line.kind, nick: line.nick,
                text: line.text, isSelf: line.isSelf, isHighlight: false
            ))
        }
        nextLineID += 1
        buffers[index].lines.append(ChatLine(
            id: nextLineID, date: lines.last?.date ?? Date(), kind: .info, nick: nil,
            text: Self.earlierMessagesText, isSelf: false, isHighlight: false, isDivider: true
        ))
        let overflow = buffers[index].lines.count - Self.maximumLinesPerBuffer
        if overflow > 0 {
            buffers[index].lines.removeFirst(overflow)
        }
    }

    static let earlierMessagesText = "Above: earlier messages from your logs"

    /// "Tuesday, 22 December 2026" (in the user's language and date format).
    func dayDividerText(for date: Date) -> String {
        date.formatted(
            Date.FormatStyle(locale: dividerLocale, calendar: dividerCalendar, timeZone: dividerCalendar.timeZone)
                .weekday(.wide).day().month(.wide).year()
        )
    }

    /// Adds a date line when the window's last line is from another day (or
    /// `always`). Display only: not logged, never unread.
    private mutating func insertDayDividerIfNeeded(at index: Int, before date: Date, always: Bool = false) {
        if !always {
            guard let last = buffers[index].lines.last,
                  !dividerCalendar.isDate(last.date, inSameDayAs: date) else { return }
        }
        nextLineID += 1
        buffers[index].lines.append(ChatLine(
            id: nextLineID, date: date, kind: .info, nick: nil,
            text: dayDividerText(for: date), isDivider: true
        ))
    }

    /// Windows with unread messages or mentions (not the server window), keyed
    /// by buffer ID. Saved when Citron quits, so a restart (or an update)
    /// doesn't lose track of what you haven't read.
    public var unreadSnapshot: [String: UnreadCounts] {
        var result: [String: UnreadCounts] = [:]
        for buffer in buffers where buffer.kind != .server && (buffer.unreadCount > 0 || buffer.highlightCount > 0) {
            result[buffer.id] = UnreadCounts(unread: buffer.unreadCount, highlights: buffer.highlightCount)
        }
        return result
    }

    /// Bumped whenever saved counts are put back, so the app can refresh the Dock badge.
    public private(set) var restoredUnreadVersion = 0

    /// After a restart: puts saved counts back. Windows that exist now get them
    /// at once; the rest (a channel that only appears when it's joined) get
    /// them when they're created. The window you're looking at stays at zero.
    public mutating func restoreUnread(_ saved: [String: UnreadCounts]) {
        pendingUnread = saved.filter { $0.key != Self.serverBufferID }
        for id in Array(pendingUnread.keys) {
            if let index = index(of: id) { applyPendingUnread(at: index) }
        }
    }

    private mutating func applyPendingUnread(at index: Int) {
        let id = buffers[index].id
        guard let counts = pendingUnread.removeValue(forKey: id), id != activeBufferID else { return }
        buffers[index].unreadCount += max(0, counts.unread)
        buffers[index].highlightCount += max(0, counts.highlights)
        restoredUnreadVersion &+= 1
    }

    /// View → Mark All as Read: clears unread and highlight counts everywhere.
    public mutating func markAllAsRead() {
        for index in buffers.indices {
            buffers[index].unreadCount = 0
            buffers[index].highlightCount = 0
        }
    }

    /// Removes all lines from a buffer.
    public mutating func clear(bufferID: String?) {
        guard let index = index(of: bufferID) else { return }
        buffers[index].lines.removeAll()
        buffers[index].unreadCount = 0
        buffers[index].highlightCount = 0
    }

    /// Closes a channel or query window. The server window can't be closed.
    public mutating func removeBuffer(id: String) {
        guard id != Self.serverBufferID, let index = index(of: id) else { return }
        buffers.remove(at: index)
        if activeBufferID == id {
            activeBufferID = Self.serverBufferID
        }
    }

    /// Adds a local note (help text, errors) to a buffer, or the server window.
    public mutating func appendNote(_ text: String, isError: Bool = false, bufferID: String?, at date: Date = Date()) {
        append(isError ? .error : .info, text, to: index(of: bufferID) ?? 0, date: date)
    }

    public mutating func apply(_ event: SessionEvent, at date: Date = Date()) {
        switch event {
        case .connecting(let attempt):
            refusalExplained = false
            append(.info, attempt > 1 ? "Reconnecting (attempt \(attempt))…" : "Connecting…", to: 0, date: date)
        case .connected:
            append(.info, "Connected.", to: 0, date: date)
        case .registered(let nick):
            nickname = nick
            append(.info, "Registered as \(nick).", to: 0, date: date)
        case .nicknameChanged(let nick):
            nickname = nick
        case .capabilitiesChanged(let capabilities):
            enabledCapabilities = capabilities
            append(.info, "IRCv3: \(capabilities.sorted().joined(separator: ", "))", to: 0, date: date)
        case .saslSucceeded(let account):
            append(.info, "Logged in as \(account ?? "your account").", to: 0, date: date)
        case .saslFailed(let reason):
            append(.error, "SASL login failed: \(reason)", to: 0, date: date)
        case .readyToJoin:
            break
        case .message(let message):
            handle(message, date: message.serverTime ?? date)
        case .sent(let message):
            handleSent(message, date: date)
        case .disconnected(let reason, let retryIn):
            if channelListProgress.isLoading {
                channelListProgress.isLoading = false
                collectingChannelList = []
            }
            for index in buffers.indices where buffers[index].kind == .channel {
                buffers[index].isJoined = false
                buffers[index].members = [:]
            }
            var text = reason.map { "Disconnected: \($0)" } ?? "Disconnected."
            if let retryIn {
                text += " Reconnecting in \(retryIn.components.seconds)s."
            }
            append(retryIn == nil ? .info : .error, text, to: 0, date: date)
        case .fatal(let reason):
            append(.error, reason, to: 0, date: date)
        }
    }

    // MARK: - Incoming messages

    private mutating func handle(_ message: IRCMessage, date: Date) {
        let source = message.source?.nick
        let isSelf = source.map { IRCCase.fold($0) == IRCCase.fold(nickname) } ?? false
        let params = message.params

        switch message.command {
        case "PRIVMSG", "NOTICE":
            guard params.count >= 2 else { return }
            if !isSelf, let sender = message.source, !sender.isServer,
               ignoreMasks.contains(where: { IgnoreMask.matches($0, source: sender) }) {
                return
            }
            route(
                command: message.command,
                from: source,
                fromServer: message.source.map(\.isServer) ?? true,
                target: params[0],
                text: params[params.count - 1],
                isSelf: isSelf,
                date: date
            )

        case "JOIN":
            guard let channel = params.first, let source,
                  let index = channelIndex(channel, create: isSelf) else { return }
            if isSelf {
                buffers[index].name = channel
                buffers[index].isJoined = true
                buffers[index].wantsJoin = true
                buffers[index].members = [:]
                append(.join, "You joined \(channel).", to: index, date: date)
            } else {
                buffers[index].members[IRCCase.fold(source)] = ChatMember(nick: source, prefix: "")
                let mask = message.source.flatMap { src in src.host.map { "\(src.user ?? "*")@\($0)" } }
                append(.join, "\(source)\(mask.map { " (\($0))" } ?? "") joined.", to: index, date: date)
            }

        case "PART":
            guard let channel = params.first, let source,
                  let index = channelIndex(channel, create: false) else { return }
            let reason = params.count > 1 && !params[1].isEmpty ? " (\(params[1]))" : ""
            if isSelf {
                leave(index)
                append(.part, "You left \(channel)\(reason).", to: index, date: date)
            } else {
                buffers[index].members[IRCCase.fold(source)] = nil
                append(.part, "\(source) left\(reason).", to: index, date: date)
            }

        case "KICK":
            guard params.count >= 2, let index = channelIndex(params[0], create: false) else { return }
            let victim = params[1]
            let kicker = source ?? "the server"
            let reason = params.count > 2 && !params[2].isEmpty ? " (\(params[2]))" : ""
            if IRCCase.fold(victim) == IRCCase.fold(nickname) {
                leave(index)
                append(.kick, "You were kicked by \(kicker)\(reason).", to: index, date: date)
                pendingEvents.append(ChatEvent(
                    kind: .kicked, bufferID: buffers[index].id, bufferName: buffers[index].name,
                    nick: kicker, text: params.count > 2 ? params[2] : "", date: date
                ))
            } else {
                buffers[index].members[IRCCase.fold(victim)] = nil
                append(.kick, "\(victim) was kicked by \(kicker)\(reason).", to: index, date: date)
            }

        case "QUIT":
            guard let source else { return }
            let key = IRCCase.fold(source)
            let reason = params.first.map { $0.isEmpty ? "" : " (\($0))" } ?? ""
            for index in buffers.indices {
                let inChannel = buffers[index].kind == .channel && buffers[index].members[key] != nil
                let isQuery = buffers[index].kind == .query && buffers[index].id == key
                if inChannel { buffers[index].members[key] = nil }
                if inChannel || isQuery {
                    append(.quit, "\(source) quit\(reason).", to: index, date: date)
                }
            }

        case "NICK":
            guard let source, let newNick = params.first else { return }
            let oldKey = IRCCase.fold(source)
            let newKey = IRCCase.fold(newNick)
            if isSelf { nickname = newNick }
            let text = isSelf ? "You are now known as \(newNick)." : "\(source) is now known as \(newNick)."
            for index in buffers.indices {
                switch buffers[index].kind {
                case .channel:
                    if var member = buffers[index].members.removeValue(forKey: oldKey) {
                        member.nick = newNick
                        buffers[index].members[newKey] = member
                        append(.nick, text, to: index, date: date)
                    }
                case .query:
                    if buffers[index].id == oldKey, self.index(of: newKey) == nil {
                        buffers[index].id = newKey
                        buffers[index].name = newNick
                        append(.nick, text, to: index, date: date)
                    }
                case .server:
                    if isSelf { append(.nick, text, to: index, date: date) }
                }
            }

        case "TOPIC":
            guard let channel = params.first, let index = channelIndex(channel, create: false) else { return }
            let topic = params.count > 1 ? params[params.count - 1] : ""
            buffers[index].topic = topic.isEmpty ? nil : topic
            let who = source ?? "Someone"
            append(.topic, topic.isEmpty ? "\(who) cleared the topic." : "\(who) changed the topic to: \(topic)", to: index, date: date)

        case "332": // RPL_TOPIC
            guard params.count >= 3, let index = channelIndex(params[1], create: false) else { return }
            buffers[index].topic = params[2]
            append(.topic, "Topic: \(params[2])", to: index, date: date)

        case "353": // RPL_NAMREPLY
            guard params.count >= 4, let index = channelIndex(params[2], create: false) else { return }
            for token in params[3].split(separator: " ") {
                let member = parseName(String(token))
                buffers[index].members[member.id] = member
            }

        case "324": // RPL_CHANNELMODEIS: me #channel +modes args…
            guard params.count >= 3, let index = channelIndex(params[1], create: false) else { return }
            buffers[index].modes = ChannelModes()
            applyChannelModes(at: index, modes: params[2], arguments: Array(params.dropFirst(3)))

        case "MODE":
            guard let target = params.first else { return }
            let changes = params.dropFirst().joined(separator: " ")
            let who = source ?? "The server"
            if isChannelName(target), let index = channelIndex(target, create: false) {
                if params.count >= 2 {
                    applyChannelModes(at: index, modes: params[1], arguments: Array(params.dropFirst(2)))
                }
                append(.mode, "\(who) sets mode \(changes)", to: index, date: date)
            } else {
                append(.mode, "\(who) sets mode \(changes) on \(target)", to: 0, date: date)
            }

        case "321": // RPL_LISTSTART
            startChannelList()

        case "322": // RPL_LIST: me #channel users :topic
            guard params.count >= 3 else { return }
            if !channelListProgress.isLoading { startChannelList() }
            collectingChannelList.append(ChannelListing(
                name: params[1],
                userCount: Int(params[2]) ?? 0,
                topic: params.count > 3 ? params[3] : ""
            ))
            channelListProgress.receivedCount += 1

        case "323": // RPL_LISTEND
            lastChannelList = collectingChannelList
            collectingChannelList = []
            channelListProgress.isLoading = false
            channelListProgress.completedCount += 1
            append(.info, "Channel list: \(lastChannelList.count) channels. Search them in Server → Channel List… (⌘L).", to: 0, date: date)

        case "005": // RPL_ISUPPORT
            parseISupport(Array(params.dropFirst().dropLast()))

        case "INVITE":
            guard params.count >= 2 else { return }
            append(.info, "\(source ?? "Someone") invited you to \(params[1]).", to: 0, date: date)
            pendingEvents.append(ChatEvent(
                kind: .invited, bufferID: IRCCase.fold(params[1]), bufferName: params[1],
                nick: source, text: "", date: date
            ))

        case "ERROR":
            let reason = params.last ?? "Server error."
            append(.error, reason, to: 0, date: date)
            if !refusalExplained, let advice = Self.advice(forClosing: reason) {
                append(.info, advice, to: 0, date: date)
            }

        case "465": // ERR_YOUREBANNEDCREEP: refused, often with the reason (e.g. SASL required)
            let reason = params.dropFirst().joined(separator: " ")
            append(.error, reason.isEmpty ? "You are banned from this server." : reason, to: 0, date: date)
            if let advice = Self.advice(forClosing: reason) {
                append(.info, advice, to: 0, date: date)
            }
            refusalExplained = true

        case "AWAY": // away-notify: "AWAY :message" = away, "AWAY" = back
            guard let source else { return }
            setAway(source, params.last.map { !$0.isEmpty } ?? false)

        case "PING", "PONG", "CAP", "AUTHENTICATE", "BATCH", "TAGMSG",
             "ACCOUNT", "CHGHOST", "SETNAME", "333", "329", "366",
             // SASL numerics: SessionCore reports these as events (one clear line each).
             "900", "901", "902", "903", "904", "905", "906", "907", "908":
            break

        default:
            if handleWho(message) { return }
            let isNumeric = message.command.count == 3 && message.command.allSatisfy(\.isNumber)
            guard isNumeric else {
                append(.info, ([source, message.command].compactMap { $0 } + params).joined(separator: " "), to: 0, date: date)
                return
            }
            let code = Int(message.command) ?? 0
            let rest = Array(params.dropFirst()) // first param is our own nick
            var target = 0
            if rest.count >= 2, let found = index(of: IRCCase.fold(rest[0])) {
                target = found
            }
            append((400..<600).contains(code) ? .error : .info, rest.joined(separator: " "), to: target, date: date)
        }
    }

    private mutating func handleSent(_ message: IRCMessage, date: Date) {
        // With echo-message the server sends our own messages back; show those instead.
        guard message.command == "PRIVMSG" || message.command == "NOTICE",
              message.params.count >= 2,
              !enabledCapabilities.contains("echo-message") else { return }
        route(
            command: message.command,
            from: nickname,
            fromServer: false,
            target: message.params[0],
            text: message.params[message.params.count - 1],
            isSelf: true,
            date: date
        )
    }

    /// Puts a PRIVMSG or NOTICE in the right buffer.
    private mutating func route(
        command: String,
        from source: String?,
        fromServer: Bool,
        target: String,
        text rawText: String,
        isSelf: Bool,
        date: Date
    ) {
        // Our own messages to NickServ/ChanServ: hide passwords on screen and
        // in the logs (what's sent to the server is unchanged).
        var text = isSelf ? SecretMasking.masked(target: target, text: rawText) : rawText
        var kind: ChatLine.Kind = command == "NOTICE" ? .notice : .message

        // CTCP: \u{1}ACTION waves\u{1}
        if text.hasPrefix("\u{1}") {
            text.removeFirst()
            if text.hasSuffix("\u{1}") { text.removeLast() }
            if text == "ACTION" || text.hasPrefix("ACTION ") {
                kind = .action
                text = String(text.dropFirst(min(7, text.count)))
            } else {
                let verb = text.split(separator: " ", maxSplits: 1).first.map(String.init) ?? text
                let description: String
                if isSelf {
                    // Our own CTCP (echoed back with echo-message). Our automatic
                    // replies to others aren't worth showing.
                    guard command != "NOTICE" else { return }
                    description = "You sent CTCP \(verb) to \(target)."
                } else if command == "NOTICE" {
                    description = "CTCP \(verb) reply from \(source ?? "server"): \(text.dropFirst(verb.count).drop(while: { $0 == " " }))"
                } else {
                    description = "CTCP \(verb) request from \(source ?? "server")."
                }
                append(.info, description, to: 0, date: date)
                return
            }
        }

        // STATUSMSG targets like "@#channel" go to the channel.
        let channelName = String(target.drop(while: { prefixSymbols.contains($0) }))
        let index: Int
        var isNewConversation = false
        if isChannelName(channelName) {
            index = channelIndex(channelName, create: false) ?? 0
        } else if isSelf {
            guard let query = queryIndex(target, create: false) else {
                // Like mIRC's /msg: no new window, show it where the user is.
                let shown = kind == .action ? "* \(nickname) \(text)" : text
                append(.info, "→ *\(target)* \(shown)", isSelf: true, to: self.index(of: activeBufferID) ?? 0, date: date)
                return
            }
            index = query
        } else if let source, !fromServer, target != "*" {
            if kind == .notice {
                // Notices from services (NickServ…) go to the server window
                // unless a conversation with that nick is already open.
                index = queryIndex(source, create: false) ?? 0
            } else {
                isNewConversation = queryIndex(source, create: false) == nil
                index = queryIndex(source, create: true) ?? 0
            }
        } else {
            index = 0
        }

        let isPrivate = buffers[index].kind == .query && kind != .notice
        let plain = IRCFormatting.strip(text)
        let highlight = !isSelf && (isPrivate || Self.mentions(nickname, in: plain)
            || highlightWords.contains { Self.containsWord($0, in: plain) })
        append(kind, text, nick: source ?? nickname, isSelf: isSelf, highlight: highlight, to: index, date: date)

        guard !isSelf, !fromServer, let source else { return }
        let eventKind: ChatEvent.Kind? = switch (buffers[index].kind, kind) {
        case (.query, .notice), (.server, .notice): .privateNotice
        case (.query, _): isNewConversation ? .newPrivateMessage : .privateMessage
        case (.channel, .notice): .channelNotice
        case (.channel, _): highlight ? .highlight : .channelMessage
        default: nil
        }
        if let eventKind {
            pendingEvents.append(ChatEvent(
                kind: eventKind, bufferID: buffers[index].id, bufferName: buffers[index].name,
                nick: source, text: plain, date: date
            ))
        }
    }

    // MARK: - Helpers

    private mutating func startChannelList() {
        collectingChannelList = []
        channelListProgress.isLoading = true
        channelListProgress.receivedCount = 0
    }

    private func index(of id: String?) -> Int? {
        guard let id else { return nil }
        return buffers.firstIndex { $0.id == id }
    }

    private mutating func channelIndex(_ name: String, create: Bool) -> Int? {
        let id = IRCCase.fold(name)
        if let existing = index(of: id) { return existing }
        guard create else { return nil }
        buffers.append(ChatBuffer(id: id, name: name, kind: .channel))
        if pendingUnread[id] != nil { applyPendingUnread(at: buffers.count - 1) }
        return buffers.count - 1
    }

    private mutating func queryIndex(_ nick: String, create: Bool) -> Int? {
        let id = IRCCase.fold(nick)
        if let existing = index(of: id) { return existing }
        guard create else { return nil }
        buffers.append(ChatBuffer(id: id, name: nick, kind: .query))
        if pendingUnread[id] != nil { applyPendingUnread(at: buffers.count - 1) }
        return buffers.count - 1
    }

    private mutating func leave(_ index: Int) {
        buffers[index].isJoined = false
        buffers[index].wantsJoin = false
        buffers[index].members = [:]
        buffers[index].modes = ChannelModes()
    }

    private mutating func append(
        _ kind: ChatLine.Kind,
        _ text: String,
        nick: String? = nil,
        isSelf: Bool = false,
        highlight: Bool = false,
        to index: Int,
        date: Date
    ) {
        insertDayDividerIfNeeded(at: index, before: date)
        nextLineID += 1
        buffers[index].lines.append(ChatLine(
            id: nextLineID, date: date, kind: kind, nick: nick,
            text: text, isSelf: isSelf, isHighlight: highlight
        ))
        if let line = buffers[index].lines.last {
            appendedLines.append(AppendedLine(
                bufferID: buffers[index].id,
                bufferName: buffers[index].name,
                bufferKind: buffers[index].kind,
                line: line
            ))
        }
        let overflow = buffers[index].lines.count - Self.maximumLinesPerBuffer
        if overflow > 0 {
            buffers[index].lines.removeFirst(overflow)
        }
        if highlight, !isSelf, let line = buffers[index].lines.last {
            lastHighlight = HighlightEvent(
                sequence: nextLineID,
                bufferID: buffers[index].id,
                bufferName: buffers[index].name,
                line: line,
                isPrivate: buffers[index].kind == .query
            )
        }
        let countsAsUnread = !isSelf && (kind == .message || kind == .action || kind == .notice)
        if countsAsUnread, buffers[index].id != activeBufferID {
            buffers[index].unreadCount += 1
            if highlight { buffers[index].highlightCount += 1 }
        }
    }

    private func rank(of member: ChatMember) -> Int {
        member.prefix.first.flatMap { prefixSymbols.firstIndex(of: $0) } ?? prefixSymbols.count
    }

    /// Parses a NAMES entry: `@+nick` (multi-prefix) or `@nick!user@host` (userhost-in-names).
    private func parseName(_ token: String) -> ChatMember {
        let prefix = String(token.prefix(while: { prefixSymbols.contains($0) }))
        var rest = token.dropFirst(prefix.count)
        if let bang = rest.firstIndex(of: "!") {
            rest = rest[..<bang]
        }
        return ChatMember(nick: String(rest), prefix: prefix)
    }

    /// Marks someone away (or back) in every channel they're in.
    private mutating func setAway(_ nick: String, _ away: Bool) {
        let key = IRCCase.fold(nick)
        for index in buffers.indices where buffers[index].kind == .channel {
            if buffers[index].members[key]?.isAway != nil, buffers[index].members[key]?.isAway != away {
                buffers[index].members[key]?.isAway = away
            }
        }
    }

    /// WHO replies: 352 `me #channel user host server nick H|G…` gives away
    /// status. Returns true when the reply was one Citron asked for itself
    /// (not shown in the server window).
    private mutating func handleWho(_ message: IRCMessage) -> Bool {
        let params = message.params
        switch message.command {
        case "352":
            guard params.count >= 7 else { return false }
            let channel = IRCCase.fold(params[1])
            let key = IRCCase.fold(params[5])
            if let index = index(of: channel), buffers[index].members[key] != nil {
                let away = params[6].contains("G")
                if buffers[index].members[key]?.isAway != away {
                    buffers[index].members[key]?.isAway = away
                }
            }
            return silentWho.contains(channel)
        case "315": // end of WHO
            guard params.count >= 2 else { return false }
            return silentWho.remove(IRCCase.fold(params[1])) != nil
        default:
            return false
        }
    }

    private mutating func applyChannelModes(at index: Int, modes: String, arguments: [String]) {
        var adding = true
        var next = 0
        for mode in modes {
            switch mode {
            case "+":
                adding = true
            case "-":
                adding = false
            default:
                if let position = prefixModes.firstIndex(of: mode) {
                    guard next < arguments.count else { continue }
                    let key = IRCCase.fold(arguments[next])
                    next += 1
                    guard var member = buffers[index].members[key] else { continue }
                    var symbols = Set(member.prefix)
                    if adding {
                        symbols.insert(prefixSymbols[position])
                    } else {
                        symbols.remove(prefixSymbols[position])
                    }
                    member.prefix = String(prefixSymbols.filter { symbols.contains($0) })
                    buffers[index].members[key] = member
                } else if mode == "k" {
                    // The key's parameter comes with both +k and -k.
                    let value = next < arguments.count ? arguments[next] : nil
                    next += 1
                    buffers[index].modes.key = adding ? (value ?? "") : nil
                } else if mode == "l" {
                    if adding {
                        let value = next < arguments.count ? arguments[next] : nil
                        next += 1
                        buffers[index].modes.limit = value.flatMap(Int.init)
                    } else {
                        buffers[index].modes.limit = nil
                    }
                } else if modesWithParameter.contains(mode) || (adding && modesWithParameterWhenSet.contains(mode)) {
                    next += 1
                } else if adding {
                    buffers[index].modes.flags.insert(mode)
                } else {
                    buffers[index].modes.flags.remove(mode)
                }
            }
        }
    }

    private mutating func parseISupport(_ tokens: [String]) {
        for token in tokens {
            let parts = token.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard let first = parts.first else { continue }
            let key = first.uppercased()
            let value = parts.count > 1 ? String(parts[1]) : ""
            switch key {
            case "PREFIX":
                // e.g. (qaohv)~&@%+
                guard value.hasPrefix("("), let close = value.firstIndex(of: ")") else { continue }
                let modes = Array(value[value.index(after: value.startIndex)..<close])
                let symbols = Array(value[value.index(after: close)...])
                guard !modes.isEmpty, modes.count == symbols.count else { continue }
                prefixModes = modes
                prefixSymbols = symbols
            case "CHANMODES":
                let groups = value.split(separator: ",", omittingEmptySubsequences: false).map { Array($0) }
                if groups.count >= 3 {
                    modesWithParameter = Set(groups[0] + groups[1])
                    modesWithParameterWhenSet = Set(groups[2])
                }
            case "CHANTYPES":
                if !value.isEmpty { channelTypes = Set(value) }
            case "NETWORK":
                if !value.isEmpty {
                    networkName = value
                    buffers[0].name = value
                }
            default:
                break
            }
        }
    }

    /// True if `text` contains `nick` as a whole word (case-insensitive).
    /// Plain-words help for common reasons a server closes the connection.
    static func advice(forClosing reason: String) -> String? {
        let lower = reason.lowercased()
        if lower.contains("sasl"), lower.contains("required") || lower.contains("must") {
            return "This network only accepts registered nicknames from your current connection (often a VPN, cloud or mobile network). "
                + "Connect without the VPN and register your nickname with NickServ, or put your registered nickname's password in "
                + "Server Properties (⌘U) → Nickname password with \"Log in with SASL\" on."
        }
        if lower.contains("k-lined") || lower.contains("g-lined") || lower.contains("banned") {
            return "The network has banned this connection. If you think it's a mistake, contact the network's staff (see its website)."
        }
        return nil
    }

    /// A highlight word as a whole word (or phrase), ignoring case.
    static func containsWord(_ word: String, in text: String) -> Bool {
        let trimmed = word.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return false }
        let pattern = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: trimmed) + "(?![\\p{L}\\p{N}])"
        return text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    static func mentions(_ nick: String, in text: String) -> Bool {
        let target = IRCCase.fold(nick)
        guard !target.isEmpty else { return false }
        let nickCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "[]\\`_^{|}-"))
        return text.unicodeScalars
            .split { !nickCharacters.contains($0) }
            .contains { IRCCase.fold(String($0)) == target }
    }
}
