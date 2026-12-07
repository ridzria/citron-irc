import Foundation

/// One server from LimeChat's settings (Server → Import from LimeChat…).
public struct LimeChatServer: Equatable, Sendable {
    public var name: String
    public var host: String
    public var port: UInt16
    public var useTLS: Bool
    public var nickname: String
    public var realname: String
    public var useSASL: Bool
    public var autoConnect: Bool
    /// Channels LimeChat joins on connect.
    public var autoJoinChannels: [String]
    /// Channels in LimeChat's list that aren't joined automatically.
    public var otherChannels: [String]
    /// Only set when LimeChat kept the password in its settings file.
    public var serverPassword: String?
    public var nicknamePassword: String?
    /// LimeChat's ID for this server; its Keychain entries are named after it.
    public var clientID: String
    /// Login name (ident); empty = Citron's default.
    public var username: String = ""
    public var alternateNicknames: [String] = []
    /// Quit message ("Leaving comment" in LimeChat).
    public var leavingComment: String = ""
    /// Commands run after logging in ("Perform commands on login").
    public var loginCommands: [String] = []
    /// Set invisible mode (+i) on login.
    public var invisible: Bool = false
    /// Channel keys (passwords), keyed by case-folded channel name.
    public var channelKeys: [String: String] = [:]
    /// `String.Encoding` raw value LimeChat falls back to (nil = not set).
    public var fallbackEncoding: UInt?
    /// Ignore list (nicknames or masks).
    public var ignores: [String] = []

    public init(
        name: String, host: String, port: UInt16, useTLS: Bool,
        nickname: String, realname: String, useSASL: Bool, autoConnect: Bool,
        autoJoinChannels: [String], otherChannels: [String],
        serverPassword: String?, nicknamePassword: String?,
        clientID: String = ""
    ) {
        self.name = name
        self.host = host
        self.port = port
        self.useTLS = useTLS
        self.nickname = nickname
        self.realname = realname
        self.useSASL = useSASL
        self.autoConnect = autoConnect
        self.autoJoinChannels = autoJoinChannels
        self.otherChannels = otherChannels
        self.serverPassword = serverPassword
        self.nicknamePassword = nicknamePassword
        self.clientID = clientID
    }
}

/// Reads LimeChat's preferences file. LimeChat keeps its servers under
/// `world → clients`, each with `host`, `port`, `ssl`, `nick`, `channels` etc.
public enum LimeChatImport {
    public enum ImportError: Error, Equatable {
        /// The file isn't a property list, or has no LimeChat server list.
        case notLimeChatSettings
    }

    /// Where LimeChat may keep its settings, most likely first.
    public static func preferenceFiles(home: URL) -> [URL] {
        let preferences = home.appending(path: "Library/Preferences")
        return [
            preferences.appending(path: "net.limechat.LimeChat-AppStore.plist"),
            home.appending(path: "Library/Containers/net.limechat.LimeChat-AppStore/Data/Library/Preferences/net.limechat.LimeChat-AppStore.plist"),
            preferences.appending(path: "net.limechat.LimeChat.plist"),
        ]
    }

    /// LimeChat's Keychain services (App Store version first).
    public static let keychainServices = ["net.limechat.LimeChat-AppStore", "net.limechat.LimeChat"]

    /// Keychain account names LimeChat uses for a server's passwords.
    public static func keychainAccounts(clientID: String) -> (nickname: [String], server: [String]) {
        guard !clientID.isEmpty else { return ([], []) }
        return (["\(clientID)_nickservPassword"], ["\(clientID)_password", "\(clientID)_serverPassword"])
    }

    /// Networks known to accept TLS on port 6697. Hosts are matched by suffix,
    /// so "irc.rizon.net" and "irc.eu.rizon.net" both count.
    public static let secureNetworks = [
        "libera.chat", "rizon.net", "rizon.io", "oftc.net", "dal.net",
        "esper.net", "hackint.org", "snoonet.org", "geekshed.net",
    ]

    /// The secure port for a server that isn't using TLS on a network known to
    /// support it, or nil (already secure, or unknown network).
    public static func secureUpgrade(host: String, useTLS: Bool) -> UInt16? {
        guard !useTLS else { return nil }
        let host = host.lowercased()
        let known = secureNetworks.contains { host == $0 || host.hasSuffix("." + $0) }
        return known ? 6697 : nil
    }

    /// The servers in a LimeChat preferences file (XML or binary plist).
    public static func servers(fromPropertyList data: Data) throws -> [LimeChatServer] {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let root = plist as? [String: Any],
              let world = root["world"] as? [String: Any],
              let clients = world["clients"] as? [[String: Any]] else {
            throw ImportError.notLimeChatSettings
        }
        return clients.compactMap(server(from:))
    }

    static func server(from client: [String: Any]) -> LimeChatServer? {
        let host = string(client["host"])
        guard !host.isEmpty else { return nil }
        let name = string(client["name"])

        var autoJoin: [String] = []
        var other: [String] = []
        var keys: [String: String] = [:]
        for channel in client["channels"] as? [[String: Any]] ?? [] {
            // type 0 is a channel; other types are private conversations.
            guard int(channel["type"]) ?? 0 == 0 else { continue }
            let raw = string(channel["name"])
            guard !raw.isEmpty else { continue }
            let channelName = "#&!+".contains(raw.first!) ? raw : "#" + raw
            if let key = password(channel["password"]) {
                keys[IRCCase.fold(channelName)] = key
            }
            if bool(channel["auto_join"], default: false) {
                autoJoin.append(channelName)
            } else {
                other.append(channelName)
            }
        }

        let port = int(client["port"]).flatMap { (1...65_535).contains($0) ? UInt16($0) : nil } ?? 6667
        var server = LimeChatServer(
            name: name.isEmpty ? host : name,
            host: host,
            port: port,
            useTLS: bool(client["ssl"], default: false),
            nickname: string(client["nick"]),
            realname: string(client["realname"]),
            useSASL: bool(client["useSASL"], default: true),
            autoConnect: bool(client["auto_connect"], default: false),
            autoJoinChannels: autoJoin,
            otherChannels: other,
            serverPassword: password(client["password"]),
            nicknamePassword: password(client["nickPassword"]),
            clientID: string(client["clientID"])
        )
        server.username = string(client["username"])
        server.alternateNicknames = strings(client["alt_nicks"])
        server.leavingComment = string(client["leaving_comment"])
        server.loginCommands = strings(client["login_commands"])
        server.invisible = bool(client["invisible"], default: false)
        server.channelKeys = keys
        // LimeChat ignores: plain strings, or items with a "nick" (newer versions).
        server.ignores = (client["ignores"] as? [Any] ?? []).compactMap { item in
            let nick = (item as? String) ?? string((item as? [String: Any])?["nick"])
            return nick.isEmpty ? nil : IgnoreMask.normalize(nick)
        }
        // LimeChat stores NSStringEncoding numbers (5 = ISO Latin-1).
        if let encoding = int(client["fallback_encoding"]), encoding > 0 {
            server.fallbackEncoding = UInt(encoding)
        }
        return server
    }

    // MARK: - Values (plists may store numbers, booleans or strings)

    private static func string(_ value: Any?) -> String {
        (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private static func strings(_ value: Any?) -> [String] {
        (value as? [Any] ?? []).compactMap { item in
            let text = string(item)
            return text.isEmpty ? nil : text
        }
    }

    private static func password(_ value: Any?) -> String? {
        guard let text = value as? String, !text.isEmpty else { return nil }
        return text
    }

    private static func int(_ value: Any?) -> Int? {
        switch value {
        case let number as NSNumber: number.intValue
        case let text as String: Int(text)
        default: nil
        }
    }

    private static func bool(_ value: Any?, default fallback: Bool) -> Bool {
        switch value {
        case let number as NSNumber: number.boolValue
        case let text as String: ["1", "true", "yes"].contains(text.lowercased())
        default: fallback
        }
    }
}

/// LimeChat's Preferences → Event choices (only saved once you change them).
public struct LimeChatEventSettings: Equatable, Sendable {
    public init() {}

    /// Keyed by `ChatEvent.Kind` raw value → sound name ("Beep", "Glass", …).
    public var sounds: [String: String] = [:]
    /// Keyed by `ChatEvent.Kind` raw value → notify on/off.
    public var notify: [String: Bool] = [:]

    public var isEmpty: Bool { sounds.isEmpty && notify.isEmpty }
    public var count: Int { Set(sounds.keys).union(notify.keys).count }

    /// LimeChat's event names → Citron's events.
    static let names: [String: ChatEvent.Kind] = [
        "Login": .loggedIn, "Disconnect": .disconnected, "Highlight": .highlight,
        "Newtalk": .newPrivateMessage, "Kicked": .kicked, "Invited": .invited,
        "ChannelText": .channelMessage, "ChannelNotice": .channelNotice,
        "TalkText": .privateMessage, "TalkNotice": .privateNotice,
    ]

    /// Reads `event<Name>Sound` and `event<Name>Growl` from LimeChat's preferences.
    public static func read(fromPropertyList data: Data) -> LimeChatEventSettings {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let root = plist as? [String: Any] else { return LimeChatEventSettings() }
        var result = LimeChatEventSettings()
        for (name, kind) in names {
            if let sound = root["event\(name)Sound"] as? String {
                result.sounds[kind.rawValue] = sound == "-" ? "" : sound
            }
            if let notify = root["event\(name)Growl"] as? NSNumber {
                result.notify[kind.rawValue] = notify.boolValue
            }
        }
        return result
    }
}
