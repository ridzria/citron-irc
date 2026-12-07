import Foundation
import SessionKit

/// One server in the server list. Saved in UserDefaults; passwords are kept
/// separately in the Keychain (see `Keychain`), never in this struct.
struct ServerSettings: Codable, Equatable, Identifiable {
    var id = UUID()
    /// Name shown in the sidebar, e.g. "Rizon".
    var name = "Libera.Chat"
    var host = "irc.libera.chat"
    var port: UInt16 = 6697
    var useTLS = true
    var nickname = ""
    var realname = "Citron user"
    /// Channels to join on connect, separated by spaces or commas.
    var channels = ""
    /// Log in with SASL when the server supports it (otherwise NickServ IDENTIFY).
    var useSASL = true
    /// Connect when Citron starts.
    var autoConnect = false
    /// Save this server's channels and conversations to the chat logs.
    var saveLogs = true
    /// Channels you were in last time (rejoined on the next launch, like LimeChat).
    var rememberedChannels: [String] = []
    /// Channels kept in the sidebar but not joined automatically (like
    /// LimeChat's channel list). Join them from the right-click menu.
    var savedChannels: [String] = []
    /// Channel keys (passwords), keyed by case-folded channel name.
    var channelKeys: [String: String] = [:]
    /// Login name (ident). Empty = the nickname in lower case.
    var username = ""
    /// Tried in order when the nickname is taken.
    var alternateNicknames: [String] = []
    /// Quit message. Empty = Citron's default.
    var quitMessage = ""
    /// Typed in the server window after logging in (e.g. "/mode me +x").
    var loginCommands: [String] = []
    /// Set invisible mode (+i) after connecting.
    var invisible = false

    init() {}

    // MARK: - Presets (Server → Add Server…)

    static let libera = ServerSettings(name: "Libera.Chat", host: "irc.libera.chat")
    static let rizon = ServerSettings(name: "Rizon", host: "irc.rizon.net")
    static let oftc = ServerSettings(name: "OFTC", host: "irc.oftc.net")
    static let custom = ServerSettings(name: "", host: "")
    static let presets: [ServerSettings] = [.libera, .rizon, .oftc, .custom]

    private init(name: String, host: String) {
        self.name = name
        self.host = host
    }

    // MARK: - Derived

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? host : trimmed
    }

    var isComplete: Bool {
        !host.trimmingCharacters(in: .whitespaces).isEmpty
            && !nickname.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var channelList: [String] {
        Self.parseChannels(channels)
    }

    /// "#a b, &c" → ["#a", "#b", "&c"].
    static func parseChannels(_ text: String) -> [String] {
        text
            .split(whereSeparator: { $0 == " " || $0 == "," })
            .map { name -> String in
                let channel = String(name)
                return channel.first == "#" || channel.first == "&" ? channel : "#" + channel
            }
    }

    /// "Join channels" plus the channels you had open last time, without duplicates.
    var joinList: [String] {
        var seen = Set<String>()
        return (channelList + rememberedChannels).filter { seen.insert(IRCCase.fold($0)).inserted }
    }

    /// A copy with a new identity, for Server → Copy Server.
    func duplicated() -> ServerSettings {
        var copy = self
        copy.id = UUID()
        copy.name = "\(displayName) copy"
        copy.autoConnect = false
        copy.rememberedChannels = []
        return copy
    }

    func makeConfig(serverPassword: String?, nicknamePassword: String?) -> IRCServerConfig {
        let nick = nickname.trimmingCharacters(in: .whitespaces)
        let password = nicknamePassword.flatMap { $0.isEmpty ? nil : $0 }
        let login = username.trimmingCharacters(in: .whitespaces)
        return IRCServerConfig(
            host: host.trimmingCharacters(in: .whitespaces),
            port: port,
            useTLS: useTLS,
            nickname: nick,
            alternateNicknames: alternateNicknames,
            username: login.isEmpty ? nick.lowercased() : login,
            realname: realname.isEmpty ? nick : realname,
            serverPassword: serverPassword.flatMap { $0.isEmpty ? nil : $0 },
            sasl: useSASL ? password.map { SASLCredentials(account: nick, password: $0) } : nil,
            nickServPassword: password,
            autojoin: joinList,
            autojoinKeys: channelKeys,
            clientVersion: "Citron \(Self.appVersion)"
        )
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    // MARK: - Keychain account names

    var serverPasswordKey: String { "\(id.uuidString).server-password" }
    var nicknamePasswordKey: String { "\(id.uuidString).nickname-password" }

    // MARK: - Codable (tolerates settings saved by older versions)

    private enum CodingKeys: String, CodingKey {
        case id, name, host, port, useTLS, nickname, realname, channels, useSASL, autoConnect
        case saveLogs, rememberedChannels, savedChannels
        case channelKeys, username, alternateNicknames, quitMessage, loginCommands, invisible
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = ServerSettings()
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        host = try container.decodeIfPresent(String.self, forKey: .host) ?? defaults.host
        name = try container.decodeIfPresent(String.self, forKey: .name)
            ?? (host.lowercased() == "irc.libera.chat" ? "Libera.Chat" : host)
        port = try container.decodeIfPresent(UInt16.self, forKey: .port) ?? defaults.port
        useTLS = try container.decodeIfPresent(Bool.self, forKey: .useTLS) ?? defaults.useTLS
        nickname = try container.decodeIfPresent(String.self, forKey: .nickname) ?? ""
        realname = try container.decodeIfPresent(String.self, forKey: .realname) ?? defaults.realname
        channels = try container.decodeIfPresent(String.self, forKey: .channels) ?? ""
        useSASL = try container.decodeIfPresent(Bool.self, forKey: .useSASL) ?? true
        autoConnect = try container.decodeIfPresent(Bool.self, forKey: .autoConnect) ?? false
        saveLogs = try container.decodeIfPresent(Bool.self, forKey: .saveLogs) ?? true
        rememberedChannels = try container.decodeIfPresent([String].self, forKey: .rememberedChannels) ?? []
        savedChannels = try container.decodeIfPresent([String].self, forKey: .savedChannels) ?? []
        channelKeys = try container.decodeIfPresent([String: String].self, forKey: .channelKeys) ?? [:]
        username = try container.decodeIfPresent(String.self, forKey: .username) ?? ""
        alternateNicknames = try container.decodeIfPresent([String].self, forKey: .alternateNicknames) ?? []
        quitMessage = try container.decodeIfPresent(String.self, forKey: .quitMessage) ?? ""
        loginCommands = try container.decodeIfPresent([String].self, forKey: .loginCommands) ?? []
        invisible = try container.decodeIfPresent(Bool.self, forKey: .invisible) ?? false
    }
}

/// The saved server list.
enum ServerStore {
    private static let key = "servers.v1"
    /// Batch 3–4 stored a single server here.
    private static let legacyKey = "serverSettings.v1"

    static func load() -> [ServerSettings] {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: key),
           let servers = try? JSONDecoder().decode([ServerSettings].self, from: data) {
            return servers
        }
        if let data = defaults.data(forKey: legacyKey),
           let server = try? JSONDecoder().decode(ServerSettings.self, from: data) {
            let migrated = [server]
            save(migrated)
            return migrated
        }
        return []
    }

    static func save(_ servers: [ServerSettings]) {
        if let data = try? JSONEncoder().encode(servers) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
