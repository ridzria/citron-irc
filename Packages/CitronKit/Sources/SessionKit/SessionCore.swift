import Foundation
import IRCKit

/// Messages to send and events to report after handling one input.
public struct SessionOutput: Sendable, Equatable {
    public var send: [IRCMessage] = []
    public var events: [SessionEvent] = []

    public init(send: [IRCMessage] = [], events: [SessionEvent] = []) {
        self.send = send
        self.events = events
    }
}

/// The protocol logic of one connection, with no networking.
///
/// Feed it server messages with `handle(_:)`; it returns what to send back.
/// Covers registration, IRCv3 capability negotiation (CAP 302, cap-notify),
/// SASL PLAIN, nickname collisions, PING/PONG and autojoin.
///
/// Specs: https://modern.ircdocs.horse/#connection-registration,
/// https://ircv3.net/specs/extensions/capability-negotiation,
/// https://ircv3.net/specs/extensions/sasl-3.1
public struct SessionCore: Sendable {
    public enum Phase: Sendable, Equatable {
        case idle
        /// CAP LS / REQ in progress.
        case negotiating
        /// SASL exchange in progress.
        case authenticating
        /// CAP END sent, waiting for 001.
        case registering
        case registered
    }

    /// Capabilities Citron requests when the server offers them, in request order.
    /// `sasl` is added separately, only when credentials are configured.
    public static let wantedCapabilities: [String] = [
        "cap-notify",
        "message-tags",
        "server-time",
        "batch",
        "echo-message",
        "account-notify",
        "account-tag",
        "away-notify",
        "chghost",
        "extended-join",
        "invite-notify",
        "multi-prefix",
        "setname",
        "userhost-in-names",
    ]

    /// After this many nickname retries during registration, give up.
    static let maximumNicknameRetries = 8

    public let config: IRCServerConfig
    public private(set) var phase: Phase = .idle
    public private(set) var nickname: String
    /// Capabilities the server offers, with their values (e.g. `sasl` → `PLAIN,EXTERNAL`).
    public private(set) var availableCapabilities: [String: String] = [:]
    public private(set) var enabledCapabilities: Set<String> = []

    private var pendingLS: [String] = []
    private var nicknameRetries = 0
    private var lastCTCPReply: Date?
    /// True once SASL logged us in on this connection.
    public private(set) var isLoggedInWithSASL = false
    /// Autojoin is held back until NickServ confirms the login, so channels
    /// that auto-voice/op or only admit identified users see us identified.
    public private(set) var isWaitingForIdentify = false
    private var identifyDeadline: Date?

    /// The longest Citron waits for NickServ before joining anyway.
    public static let identifyWait: TimeInterval = 5

    /// Minimum time between automatic CTCP replies (protects against CTCP floods).
    static let ctcpReplyInterval: TimeInterval = 2

    public init(config: IRCServerConfig) {
        self.config = config
        self.nickname = config.nickname
    }

    /// Call when the socket is connected. Returns the registration burst.
    public mutating func start() -> SessionOutput {
        phase = .negotiating
        nickname = config.nickname
        nicknameRetries = 0
        isLoggedInWithSASL = false
        isWaitingForIdentify = false
        identifyDeadline = nil
        availableCapabilities = [:]
        enabledCapabilities = []
        pendingLS = []

        var output = SessionOutput()
        output.send.append(IRCMessage(command: "CAP", params: ["LS", "302"]))
        if let password = config.serverPassword, !password.isEmpty {
            output.send.append(IRCMessage(command: "PASS", params: [password]))
        }
        output.send.append(IRCMessage(command: "NICK", params: [config.nickname]))
        output.send.append(IRCMessage(command: "USER", params: [config.username, "0", "*", config.realname]))
        return output
    }

    /// Shown when the server refuses the connection (465): Citron stops retrying.
    public static let bannedStopReason =
        "Citron stopped reconnecting because the network refused this connection. Fix the cause above, then use Server → Connect."

    /// Handles one message from the server.
    public mutating func handle(_ message: IRCMessage, now: Date = Date()) -> SessionOutput {
        var output = SessionOutput()
        switch message.command {
        case "PING":
            output.send.append(IRCMessage(command: "PONG", params: message.params))

        case "PRIVMSG":
            if let reply = ctcpReply(to: message, now: now) {
                output.send.append(reply)
            }

        case "CAP":
            handleCap(message, into: &output)

        case "AUTHENTICATE":
            if phase == .authenticating, message.params.first == "+", let sasl = config.sasl {
                output.send += Self.saslPlainChunks(account: sasl.account, password: sasl.password)
                    .map { IRCMessage(command: "AUTHENTICATE", params: [$0]) }
            }

        case "900": // RPL_LOGGEDIN (SASL, or NickServ IDENTIFY on Libera/Atheme)
            let account = message.params.count >= 3 ? message.params[2] : nil
            if isWaitingForIdentify {
                joinNow(into: &output)
            } else {
                output.events.append(.saslSucceeded(account: account))
            }

        case "903", "907": // RPL_SASLSUCCESS, ERR_SASLALREADY
            isLoggedInWithSASL = true
            if phase == .authenticating {
                endNegotiation(into: &output)
            }

        case "902", "904", "905", "906": // nick locked, failed, too long, aborted
            if phase == .authenticating {
                let reason = message.params.last ?? "SASL authentication failed"
                if config.sasl?.required == true {
                    phase = .idle
                    output.events.append(.fatal(reason: "SASL authentication failed: \(reason)"))
                } else {
                    output.events.append(.saslFailed(reason: reason))
                    endNegotiation(into: &output)
                }
            }

        case "001": // RPL_WELCOME
            phase = .registered
            if let assigned = message.params.first, !assigned.isEmpty {
                nickname = assigned
            }
            output.events.append(.registered(nickname: nickname))
            if !isLoggedInWithSASL, let password = config.nickServPassword, !password.isEmpty {
                output.send.append(IRCMessage(command: "PRIVMSG", params: ["NickServ", "IDENTIFY \(password)"]))
                isWaitingForIdentify = true
                identifyDeadline = now.addingTimeInterval(Self.identifyWait)
            } else {
                joinNow(into: &output)
            }

        case "MODE":
            // Rizon/Anope: "+r" on our own nickname means NickServ accepted us.
            if isWaitingForIdentify,
               message.params.count >= 2,
               IRCCase.fold(message.params[0]) == IRCCase.fold(nickname),
               message.params[1].hasPrefix("+"), message.params[1].contains("r") {
                joinNow(into: &output)
            }

        case "NOTICE":
            if isWaitingForIdentify,
               message.source?.nick.lowercased() == "nickserv",
               let text = message.params.last,
               Self.isIdentifyAnswer(text) {
                joinNow(into: &output)
            }

        case "465": // ERR_YOUREBANNEDCREEP: the server refuses this connection (K-line)
            // Reconnecting would only be refused again, and hammering a ban
            // can make it longer. Stop and let the user fix the cause.
            phase = .idle
            output.events.append(.fatal(reason: Self.bannedStopReason))

        case "432", "433": // ERR_ERRONEUSNICKNAME, ERR_NICKNAMEINUSE
            guard phase != .registered, phase != .idle else { break }
            guard nicknameRetries < Self.maximumNicknameRetries else {
                phase = .idle
                output.events.append(.fatal(reason: "No available nickname (last tried \(nickname))."))
                break
            }
            let next = nicknameRetries < config.alternateNicknames.count
                ? config.alternateNicknames[nicknameRetries]
                : nickname + "_"
            nicknameRetries += 1
            nickname = next
            output.send.append(IRCMessage(command: "NICK", params: [next]))

        case "NICK":
            if let source = message.source,
               source.nick.lowercased() == nickname.lowercased(),
               let newNickname = message.params.first {
                nickname = newNickname
                output.events.append(.nicknameChanged(newNickname))
            }

        default:
            break
        }
        if isWaitingForIdentify, let deadline = identifyDeadline, now >= deadline {
            joinNow(into: &output)
        }
        return output
    }

    /// Joins anyway if NickServ hasn't answered in time. IRCSession calls this
    /// after `identifyWait` seconds.
    public mutating func checkIdentifyTimeout(now: Date = Date()) -> SessionOutput {
        var output = SessionOutput()
        if isWaitingForIdentify, let deadline = identifyDeadline, now >= deadline {
            joinNow(into: &output)
        }
        return output
    }

    private mutating func joinNow(into output: inout SessionOutput) {
        isWaitingForIdentify = false
        identifyDeadline = nil
        if let join = Self.joinMessage(config.autojoin, keys: config.autojoinKeys) {
            output.send.append(join)
        }
        output.events.append(.readyToJoin)
    }

    /// One JOIN for several channels. Channels with a key (password) go first,
    /// because JOIN pairs keys with channels in order: `JOIN #a,#b,#c keyA,keyB`.
    public static func joinMessage(_ channels: [String], keys: [String: String]) -> IRCMessage? {
        guard !channels.isEmpty else { return nil }
        func key(_ channel: String) -> String? {
            keys[IRCCase.fold(channel)].flatMap { $0.isEmpty ? nil : $0 }
        }
        let keyed = channels.filter { key($0) != nil }
        let open = channels.filter { key($0) == nil }
        var params = [(keyed + open).joined(separator: ",")]
        if !keyed.isEmpty {
            params.append(keyed.compactMap(key).joined(separator: ","))
        }
        return IRCMessage(command: "JOIN", params: params)
    }

    /// NickServ's answer to IDENTIFY — success or failure; either way, stop waiting.
    static func isIdentifyAnswer(_ text: String) -> Bool {
        let lower = text.lowercased()
        return [
            "password accepted", "you are now identified", "now recognized", "you are now logged in",
            "invalid password", "password incorrect", "incorrect password",
            "isn't registered", "is not registered", "is not a registered",
        ].contains { lower.contains($0) }
    }

    // MARK: - CTCP

    /// Answers CTCP VERSION, PING, TIME and CLIENTINFO like mIRC does.
    /// ACTION is a normal message and gets no reply.
    private mutating func ctcpReply(to message: IRCMessage, now: Date) -> IRCMessage? {
        guard phase == .registered,
              let sender = message.source?.nick,
              sender.lowercased() != nickname.lowercased(),
              message.params.count >= 2 else { return nil }
        var text = message.params[message.params.count - 1]
        guard text.hasPrefix("\u{1}") else { return nil }
        text.removeFirst()
        if text.hasSuffix("\u{1}") { text.removeLast() }
        let parts = text.split(separator: " ", maxSplits: 1)
        guard let verb = parts.first?.uppercased(), verb != "ACTION" else { return nil }
        let argument = parts.count > 1 ? String(parts[1]) : ""

        let payload: String
        switch verb {
        case "VERSION":
            payload = "VERSION \(config.clientVersion) (macOS) — https://github.com/ridzria/citron-irc"
        case "PING":
            payload = argument.isEmpty ? "PING" : "PING \(argument)"
        case "TIME":
            payload = "TIME \(now.formatted(.dateTime.weekday().day().month().year().hour().minute().second().timeZone()))"
        case "CLIENTINFO":
            payload = "CLIENTINFO ACTION CLIENTINFO PING TIME VERSION"
        default:
            return nil
        }
        if let last = lastCTCPReply, now.timeIntervalSince(last) < Self.ctcpReplyInterval {
            return nil
        }
        lastCTCPReply = now
        return IRCMessage(command: "NOTICE", params: [sender, "\u{1}\(payload)\u{1}"])
    }

    // MARK: - Capability negotiation

    private mutating func handleCap(_ message: IRCMessage, into output: inout SessionOutput) {
        guard message.params.count >= 2 else { return }
        let subcommand = message.params[1].uppercased()
        let list = message.params.count >= 3 ? message.params[message.params.count - 1] : ""
        let tokens = list.split(separator: " ").map(String.init)

        switch subcommand {
        case "LS":
            pendingLS += tokens
            // Multiline reply: `CAP * LS * :caps…` means more lines follow.
            let moreToCome = message.params.count >= 4 && message.params[2] == "*"
            guard !moreToCome else { return }
            for token in pendingLS {
                let cap = Self.splitCapability(token)
                availableCapabilities[cap.name] = cap.value
            }
            pendingLS = []
            guard phase == .negotiating else { return }
            let request = capabilitiesToRequest(from: Set(availableCapabilities.keys))
            if request.isEmpty {
                endNegotiation(into: &output)
            } else {
                output.send.append(IRCMessage(command: "CAP", params: ["REQ", request.joined(separator: " ")]))
            }

        case "ACK":
            for token in tokens {
                if token.hasPrefix("-") {
                    enabledCapabilities.remove(String(token.dropFirst()))
                } else {
                    enabledCapabilities.insert(token)
                }
            }
            output.events.append(.capabilitiesChanged(enabledCapabilities))
            if phase == .negotiating {
                if tokens.contains("sasl"), config.sasl != nil {
                    phase = .authenticating
                    output.send.append(IRCMessage(command: "AUTHENTICATE", params: ["PLAIN"]))
                } else {
                    endNegotiation(into: &output)
                }
            }

        case "NAK":
            if phase == .negotiating {
                endNegotiation(into: &output)
            }

        case "NEW": // cap-notify
            var offered: Set<String> = []
            for token in tokens {
                let cap = Self.splitCapability(token)
                availableCapabilities[cap.name] = cap.value
                offered.insert(cap.name)
            }
            let request = capabilitiesToRequest(from: offered)
                .filter { $0 != "sasl" && !enabledCapabilities.contains($0) }
            if !request.isEmpty {
                output.send.append(IRCMessage(command: "CAP", params: ["REQ", request.joined(separator: " ")]))
            }

        case "DEL": // cap-notify
            var changed = false
            for token in tokens {
                availableCapabilities[token] = nil
                if enabledCapabilities.remove(token) != nil { changed = true }
            }
            if changed {
                output.events.append(.capabilitiesChanged(enabledCapabilities))
            }

        default:
            break
        }
    }

    private func capabilitiesToRequest(from offered: Set<String>) -> [String] {
        var request = Self.wantedCapabilities.filter { offered.contains($0) }
        if config.sasl != nil, offered.contains("sasl") {
            let mechanisms = availableCapabilities["sasl"] ?? ""
            if mechanisms.isEmpty || mechanisms.split(separator: ",").contains("PLAIN") {
                request.append("sasl")
            }
        }
        return request
    }

    private mutating func endNegotiation(into output: inout SessionOutput) {
        phase = .registering
        output.send.append(IRCMessage(command: "CAP", params: ["END"]))
    }

    static func splitCapability(_ token: String) -> (name: String, value: String) {
        guard let equals = token.firstIndex(of: "=") else { return (token, "") }
        return (String(token[..<equals]), String(token[token.index(after: equals)...]))
    }

    /// SASL PLAIN payload (`account NUL account NUL password`), base64-encoded and
    /// split into 400-byte `AUTHENTICATE` chunks. A final `+` marks a payload whose
    /// last chunk is exactly 400 bytes.
    static func saslPlainChunks(account: String, password: String) -> [String] {
        let encoded = Data("\(account)\0\(account)\0\(password)".utf8).base64EncodedString()
        var chunks: [String] = []
        var rest = Substring(encoded)
        while !rest.isEmpty {
            chunks.append(String(rest.prefix(400)))
            rest = rest.dropFirst(400)
        }
        if chunks.isEmpty || chunks.last?.count == 400 {
            chunks.append("+")
        }
        return chunks
    }
}
