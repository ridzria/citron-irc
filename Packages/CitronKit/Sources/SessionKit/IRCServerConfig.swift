import Foundation

/// Everything needed to connect and register on one IRC network.
///
/// - Note: Passwords are held in memory only for now. Before settings are
///   persisted, they must move to the Keychain (see docs/PLAN.md).
public struct IRCServerConfig: Sendable, Hashable, Codable {
    /// How to reach the server.
    public enum Proxy: Sendable, Hashable, Codable {
        /// Whatever macOS is set to (System Settings → Network → Proxies).
        case system
        /// Always connect directly.
        case none
        case socks5(host: String, port: UInt16, username: String?, password: String?)
    }

    public var host: String
    public var port: UInt16
    public var useTLS: Bool
    public var nickname: String
    /// Tried in order when the nickname is taken; after that `_` is appended.
    public var alternateNicknames: [String]
    public var username: String
    public var realname: String
    /// Server password sent with `PASS` (often used for bouncers).
    public var serverPassword: String?
    public var sasl: SASLCredentials?
    /// Sent as `PRIVMSG NickServ :IDENTIFY <password>` after registering,
    /// unless SASL already logged us in. Covers networks without SASL (e.g. Rizon).
    public var nickServPassword: String?
    /// Channels joined after registration.
    public var autojoin: [String]
    /// Channel keys (passwords), keyed by case-folded channel name.
    public var autojoinKeys: [String: String]
    /// Sent in reply to CTCP VERSION, e.g. "Citron 0.1".
    public var clientVersion: String
    public var proxy: Proxy
    /// Accept self-signed or otherwise invalid TLS certificates.
    public var allowInvalidCertificates: Bool
    /// `String.Encoding` raw value for lines that aren't valid UTF-8.
    public var fallbackEncoding: UInt

    public init(
        host: String,
        port: UInt16 = 6697,
        useTLS: Bool = true,
        nickname: String,
        alternateNicknames: [String] = [],
        username: String? = nil,
        realname: String? = nil,
        serverPassword: String? = nil,
        sasl: SASLCredentials? = nil,
        nickServPassword: String? = nil,
        autojoin: [String] = [],
        autojoinKeys: [String: String] = [:],
        clientVersion: String = "Citron",
        proxy: Proxy = .system,
        allowInvalidCertificates: Bool = false,
        fallbackEncoding: UInt = String.Encoding.isoLatin1.rawValue
    ) {
        self.host = host
        self.port = port
        self.useTLS = useTLS
        self.nickname = nickname
        self.alternateNicknames = alternateNicknames
        self.username = username ?? nickname
        self.realname = realname ?? nickname
        self.serverPassword = serverPassword
        self.sasl = sasl
        self.nickServPassword = nickServPassword
        self.autojoin = autojoin
        self.autojoinKeys = autojoinKeys
        self.clientVersion = clientVersion
        self.proxy = proxy
        self.allowInvalidCertificates = allowInvalidCertificates
        self.fallbackEncoding = fallbackEncoding
    }
}

/// SASL PLAIN credentials (https://ircv3.net/specs/extensions/sasl-3.1).
public struct SASLCredentials: Sendable, Hashable, Codable {
    public var account: String
    public var password: String
    /// If true, a SASL failure disconnects instead of continuing unauthenticated.
    public var required: Bool

    public init(account: String, password: String, required: Bool = false) {
        self.account = account
        self.password = password
        self.required = required
    }
}
