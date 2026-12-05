import Foundation
import SessionKit

/// Connection settings, saved in UserDefaults. No passwords here: SASL and
/// server passwords arrive with Keychain storage in a later batch.
struct ServerSettings: Codable, Equatable {
    var host = "irc.libera.chat"
    var port: UInt16 = 6697
    var useTLS = true
    var nickname = ""
    var realname = "Citron user"
    /// Channels to join on connect, separated by spaces or commas.
    var channels = "#citron-test"

    var displayName: String {
        host.lowercased() == "irc.libera.chat" ? "Libera.Chat" : host
    }

    var isComplete: Bool {
        !host.trimmingCharacters(in: .whitespaces).isEmpty
            && !nickname.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var channelList: [String] {
        channels
            .split(whereSeparator: { $0 == " " || $0 == "," })
            .map { name -> String in
                let channel = String(name)
                return channel.first == "#" || channel.first == "&" ? channel : "#" + channel
            }
    }

    func makeConfig() -> IRCServerConfig {
        let nick = nickname.trimmingCharacters(in: .whitespaces)
        return IRCServerConfig(
            host: host.trimmingCharacters(in: .whitespaces),
            port: port,
            useTLS: useTLS,
            nickname: nick,
            username: nick.lowercased(),
            realname: realname.isEmpty ? nick : realname,
            autojoin: channelList,
            clientVersion: "Citron \(Self.appVersion)"
        )
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    // MARK: - Storage

    private static let defaultsKey = "serverSettings.v1"

    static func load() -> ServerSettings {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let settings = try? JSONDecoder().decode(ServerSettings.self, from: data) else {
            return ServerSettings()
        }
        return settings
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }
}
