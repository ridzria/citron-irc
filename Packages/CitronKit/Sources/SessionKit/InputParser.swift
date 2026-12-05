import Foundation
import IRCKit

/// What to do with a line typed in the input box.
public enum InputCommand: Sendable, Equatable {
    case send([IRCMessage])
    case openQuery(String)
    case disconnect(reason: String?)
    /// Show this text to the user (usage help, mistakes).
    case error(String)
}

/// Turns typed text into IRC messages. Plain text goes to the current
/// channel or query; `/commands` cover the usual LimeChat/mIRC set, and any
/// unknown `/command` is sent to the server as-is.
public enum InputParser {
    /// Maximum bytes of message text per PRIVMSG, leaving room for the
    /// `:nick!user@host PRIVMSG #target :` prefix within IRC's 512-byte limit.
    public static let maximumMessageBytes = 350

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

        switch command {
        case "join", "j":
            guard !rest.isEmpty else { return .error("Usage: /join #channel") }
            let (channels, keys) = splitWord(rest)
            let names = channels.split(separator: ",").map { name -> String in
                let channel = String(name)
                return channel.first == "#" || channel.first == "&" ? channel : "#" + channel
            }
            return .send([IRCMessage(command: "JOIN", params: [names.joined(separator: ",")] + (keys.isEmpty ? [] : [keys]))])

        case "part", "leave":
            var channel = isChannel ? target : nil
            var reason = rest
            if rest.first == "#" || rest.first == "&" {
                let (named, remainder) = splitWord(rest)
                channel = named
                reason = remainder
            }
            guard let channel else { return .error("Usage: /part #channel [reason]") }
            return .send([IRCMessage(command: "PART", params: [channel] + (reason.isEmpty ? [] : [reason]))])

        case "msg", "privmsg":
            let (nick, text) = splitWord(rest)
            guard !nick.isEmpty, !text.isEmpty else { return .error("Usage: /msg nick message") }
            return .send(privmsgs(to: nick, text: text))

        case "query":
            let (nick, _) = splitWord(rest)
            guard !nick.isEmpty else { return .error("Usage: /query nick") }
            return .openQuery(nick)

        case "me":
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
            var channel = isChannel ? target : nil
            var text = rest
            if rest.first == "#" || rest.first == "&" {
                let (named, remainder) = splitWord(rest)
                channel = named
                text = remainder
            }
            guard let channel else { return .error("Usage: /topic #channel [new topic]") }
            return .send([IRCMessage(command: "TOPIC", params: [channel] + (text.isEmpty ? [] : [text]))])

        case "quit", "disconnect":
            return .disconnect(reason: rest.isEmpty ? nil : rest)

        case "whois":
            let (nick, _) = splitWord(rest)
            guard !nick.isEmpty else { return .error("Usage: /whois nick") }
            return .send([IRCMessage(command: "WHOIS", params: [nick])])

        case "away":
            return .send([IRCMessage(command: "AWAY", params: rest.isEmpty ? [] : [rest])])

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

    /// First word and the rest (leading spaces removed).
    private static func splitWord(_ text: some StringProtocol) -> (String, String) {
        let trimmed = text.drop(while: { $0 == " " })
        guard let space = trimmed.firstIndex(of: " ") else { return (String(trimmed), "") }
        return (String(trimmed[..<space]), String(trimmed[space...].drop(while: { $0 == " " })))
    }
}
