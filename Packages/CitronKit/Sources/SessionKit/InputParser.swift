import Foundation
import IRCKit

/// What to do with a line typed in the input box.
public enum InputCommand: Sendable, Equatable {
    case send([IRCMessage])
    /// Open (or switch to) a conversation, then send `messages` there.
    case openQuery(String, messages: [IRCMessage])
    case disconnect(reason: String?)
    /// Clear the current window's lines.
    case clear
    /// Close the current window (leaving the channel first).
    case close
    case help
    /// Show this text to the user (usage help, mistakes).
    case error(String)
}

/// Turns typed text into IRC messages, following mIRC's commands
/// (https://www.mirc.com/help/html/basic_irc_commands.html). Plain text goes
/// to the current channel or query; unknown `/commands` go to the server as typed.
public enum InputParser {
    /// Maximum bytes of message text per PRIVMSG, leaving room for the
    /// `:nick!user@host PRIVMSG #target :` prefix within IRC's 512-byte limit.
    public static let maximumMessageBytes = 350
    /// Status modes per MODE line (/op a b c d → two lines).
    static let modesPerLine = 3

    public static let helpLines: [String] = [
        "Commands (mIRC style):",
        "/join #channel [key] — join a channel",
        "/part [#channel] [reason] — leave a channel",
        "/cycle [#channel] — leave and rejoin",
        "/msg nick text — private message (no new window)",
        "/query nick [text] — open a conversation",
        "/me action — action message",
        "/notice nick text — send a notice",
        "/nick newnick — change your nickname",
        "/topic [#channel] [text] — show or change the topic",
        "/kick [#channel] nick [reason], /kickban nick [reason]",
        "/ban nick|mask, /unban mask",
        "/op, /deop, /voice, /devoice nick [nick …]",
        "/invite nick [#channel], /mode [+/-modes] [args]",
        "/whois nick, /away [message], /list",
        "/ns text, /cs text — talk to NickServ, ChanServ",
        "/ctcp nick VERSION|PING|TIME",
        "/clear, /close, /quit [message]",
        "//text — send text that starts with /",
        "Any other /command is sent to the server as typed.",
    ]

    /// - Parameters:
    ///   - input: The typed text.
    ///   - target: Name of the current channel or query, or nil in the server window.
    ///   - isChannel: Whether `target` is a channel.
    /// - Returns: nil for empty input.
    public static func parse(_ input: String, target: String?, isChannel: Bool) -> InputCommand? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // "//text" sends "/text" as a normal message.
        guard trimmed.hasPrefix("/"), !trimmed.hasPrefix("//") else {
            let text = trimmed.hasPrefix("//") ? String(trimmed.dropFirst()) : trimmed
            guard let target else {
                return .error("This is the server window. Join a channel with /join #channel, or message someone with /msg nick text.")
            }
            return .send(privmsgs(to: target, text: text))
        }

        let firstLine = trimmed.split(whereSeparator: \.isNewline).first.map(String.init) ?? trimmed
        let body = firstLine.dropFirst()
        let (name, rest) = splitWord(body)
        let command = name.lowercased()
        let currentChannel = isChannel ? target : nil

        switch command {
        case "join", "j":
            guard !rest.isEmpty else { return .error("Usage: /join #channel [key]") }
            let (channels, keys) = splitWord(rest)
            let names = channels.split(separator: ",").map { channelName(String($0)) }
            return .send([IRCMessage(command: "JOIN", params: [names.joined(separator: ",")] + (keys.isEmpty ? [] : [keys]))])

        case "part", "leave":
            let (channel, reason) = channelArgument(rest, current: currentChannel)
            guard let channel else { return .error("Usage: /part #channel [reason]") }
            return .send([IRCMessage(command: "PART", params: [channel] + (reason.isEmpty ? [] : [reason]))])

        case "cycle", "rejoin":
            let (channel, _) = channelArgument(rest, current: currentChannel)
            guard let channel else { return .error("Usage: /cycle #channel") }
            return .send([IRCMessage(command: "PART", params: [channel]), IRCMessage(command: "JOIN", params: [channel])])

        case "msg":
            let (nick, text) = splitWord(rest)
            guard !nick.isEmpty, !text.isEmpty else { return .error("Usage: /msg nick message") }
            return .send(privmsgs(to: nick, text: text))

        case "query", "privmsg":
            let (nick, text) = splitWord(rest)
            guard !nick.isEmpty else { return .error("Usage: /query nick [message]") }
            if nick.first == "#" || nick.first == "&" {
                // /privmsg #channel text: just send it.
                guard !text.isEmpty else { return .error("Usage: /privmsg #channel message") }
                return .send(privmsgs(to: nick, text: text))
            }
            return .openQuery(nick, messages: text.isEmpty ? [] : privmsgs(to: nick, text: text))

        case "me", "action":
            guard let target else { return .error("/me only works in a channel or conversation.") }
            guard !rest.isEmpty else { return .error("Usage: /me action") }
            let pieces = split(rest, maxBytes: maximumMessageBytes - 9)
            return .send(pieces.map { IRCMessage(command: "PRIVMSG", params: [target, "\u{1}ACTION \($0)\u{1}"]) })

        case "notice":
            let (nick, text) = splitWord(rest)
            guard !nick.isEmpty, !text.isEmpty else { return .error("Usage: /notice nick message") }
            return .send(split(text, maxBytes: maximumMessageBytes).map { IRCMessage(command: "NOTICE", params: [nick, $0]) })

        case "nick":
            let (nick, _) = splitWord(rest)
            guard !nick.isEmpty else { return .error("Usage: /nick newnick") }
            return .send([IRCMessage(command: "NICK", params: [nick])])

        case "topic":
            let (channel, text) = channelArgument(rest, current: currentChannel)
            guard let channel else { return .error("Usage: /topic #channel [new topic]") }
            return .send([IRCMessage(command: "TOPIC", params: [channel] + (text.isEmpty ? [] : [text]))])

        case "kick", "k":
            let (channel, afterChannel) = channelArgument(rest, current: currentChannel)
            let (nick, reason) = splitWord(afterChannel)
            guard let channel, !nick.isEmpty else { return .error("Usage: /kick [#channel] nick [reason]") }
            return .send([IRCMessage(command: "KICK", params: [channel, nick] + (reason.isEmpty ? [] : [reason]))])

        case "kickban", "kb":
            let (channel, afterChannel) = channelArgument(rest, current: currentChannel)
            let (nick, reason) = splitWord(afterChannel)
            guard let channel, !nick.isEmpty else { return .error("Usage: /kickban [#channel] nick [reason]") }
            return .send([
                IRCMessage(command: "MODE", params: [channel, "+b", banMask(nick)]),
                IRCMessage(command: "KICK", params: [channel, nick] + (reason.isEmpty ? [] : [reason])),
            ])

        case "ban", "unban":
            let (channel, afterChannel) = channelArgument(rest, current: currentChannel)
            let (who, _) = splitWord(afterChannel)
            guard let channel, !who.isEmpty else { return .error("Usage: /\(command) [#channel] nick|mask") }
            return .send([IRCMessage(command: "MODE", params: [channel, command == "ban" ? "+b" : "-b", banMask(who)])])

        case "op", "deop", "voice", "devoice":
            guard let channel = currentChannel else { return .error("/\(command) only works in a channel.") }
            let nicks = rest.split(separator: " ").map(String.init)
            guard !nicks.isEmpty else { return .error("Usage: /\(command) nick [nick …]") }
            let mode: Character = command.hasSuffix("op") ? "o" : "v"
            let sign = command.hasPrefix("de") ? "-" : "+"
            return .send(stride(from: 0, to: nicks.count, by: modesPerLine).map { start in
                let chunk = Array(nicks[start..<min(start + modesPerLine, nicks.count)])
                return IRCMessage(command: "MODE", params: [channel, sign + String(repeating: mode, count: chunk.count)] + chunk)
            })

        case "invite":
            let (nick, afterNick) = splitWord(rest)
            let (channelWord, _) = splitWord(afterNick)
            let channel = channelWord.isEmpty ? currentChannel : channelWord
            guard !nick.isEmpty, let channel else { return .error("Usage: /invite nick [#channel]") }
            return .send([IRCMessage(command: "INVITE", params: [nick, channel])])

        case "mode", "m":
            let words = rest.split(separator: " ").map(String.init)
            if let channel = currentChannel, words.isEmpty || words[0].first == "+" || words[0].first == "-" {
                return .send([IRCMessage(command: "MODE", params: [channel] + words)])
            }
            guard !words.isEmpty else { return .error("Usage: /mode #channel|nick [+/-modes] [args]") }
            return .send([IRCMessage(command: "MODE", params: words)])

        case "ns", "nickserv", "cs", "chanserv":
            guard !rest.isEmpty else { return .error("Usage: /\(command) command") }
            let service = command.hasPrefix("n") ? "NickServ" : "ChanServ"
            return .send([IRCMessage(command: "PRIVMSG", params: [service, rest])])

        case "ctcp":
            let (nick, request) = splitWord(rest)
            let (verb, arguments) = splitWord(request)
            guard !nick.isEmpty, !verb.isEmpty else { return .error("Usage: /ctcp nick VERSION|PING|TIME") }
            var payload = verb.uppercased()
            if payload == "PING", arguments.isEmpty {
                payload += " \(Int(Date().timeIntervalSince1970))"
            } else if !arguments.isEmpty {
                payload += " " + arguments
            }
            return .send([IRCMessage(command: "PRIVMSG", params: [nick, "\u{1}\(payload)\u{1}"])])

        case "quit", "disconnect":
            return .disconnect(reason: rest.isEmpty ? nil : rest)

        case "whois", "wi":
            let (nick, _) = splitWord(rest)
            guard !nick.isEmpty else { return .error("Usage: /whois nick") }
            return .send([IRCMessage(command: "WHOIS", params: [nick])])

        case "away":
            return .send([IRCMessage(command: "AWAY", params: rest.isEmpty ? [] : [rest])])

        case "clear":
            return .clear

        case "close":
            return .close

        case "help":
            return .help

        case "raw", "quote":
            return raw(rest)

        default:
            return raw(String(body))
        }
    }

    /// Splits text into pieces of at most `maxBytes` UTF-8 bytes, breaking at
    /// spaces where possible and never inside a character. Each line of a
    /// multi-line paste becomes its own piece(s); blank lines are dropped.
    public static func split(_ text: String, maxBytes: Int) -> [String] {
        var pieces: [String] = []
        for line in text.split(whereSeparator: \.isNewline) {
            var current = ""
            var currentBytes = 0
            for word in line.split(separator: " ") {
                let wordBytes = word.utf8.count
                let needed = currentBytes == 0 ? wordBytes : currentBytes + 1 + wordBytes
                if needed <= maxBytes {
                    if currentBytes > 0 { current += " " }
                    current += word
                    currentBytes = needed
                    continue
                }
                if currentBytes > 0 {
                    pieces.append(current)
                    current = ""
                    currentBytes = 0
                }
                if wordBytes <= maxBytes {
                    current = String(word)
                    currentBytes = wordBytes
                    continue
                }
                // A single word longer than the limit: cut by character.
                for character in word {
                    let characterBytes = String(character).utf8.count
                    if currentBytes + characterBytes > maxBytes {
                        pieces.append(current)
                        current = ""
                        currentBytes = 0
                    }
                    current.append(character)
                    currentBytes += characterBytes
                }
            }
            if currentBytes > 0 {
                pieces.append(current)
            }
        }
        return pieces
    }

    /// `nick` → `nick!*@*`; anything that already looks like a mask is kept.
    static func banMask(_ who: String) -> String {
        who.contains("!") || who.contains("@") || who.contains("*") ? who : "\(who)!*@*"
    }

    // MARK: - Private

    private static func privmsgs(to target: String, text: String) -> [IRCMessage] {
        split(text, maxBytes: maximumMessageBytes).map { IRCMessage(command: "PRIVMSG", params: [target, $0]) }
    }

    private static func raw(_ line: String) -> InputCommand {
        guard let message = try? IRCMessage(parsing: line) else {
            return .error("Couldn't read that as an IRC command.")
        }
        return .send([message])
    }

    private static func channelName(_ name: String) -> String {
        name.first == "#" || name.first == "&" ? name : "#" + name
    }

    /// An optional leading `#channel`, falling back to the current channel, and the rest.
    private static func channelArgument(_ text: String, current: String?) -> (String?, String) {
        if text.first == "#" || text.first == "&" {
            let (channel, rest) = splitWord(text)
            return (channel, rest)
        }
        return (current, text)
    }

    /// First word and the rest (leading spaces removed).
    private static func splitWord(_ text: some StringProtocol) -> (String, String) {
        let trimmed = text.drop(while: { $0 == " " })
        guard let space = trimmed.firstIndex(of: " ") else { return (String(trimmed), "") }
        return (String(trimmed[..<space]), String(trimmed[space...].drop(while: { $0 == " " })))
    }
}
