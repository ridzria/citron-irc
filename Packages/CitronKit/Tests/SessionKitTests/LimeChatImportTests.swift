import Foundation
import Testing
@testable import SessionKit

@Suite("LimeChat import")
struct LimeChatImportTests {
    private func plist(_ clients: [[String: Any]], format: PropertyListSerialization.PropertyListFormat = .xml) throws -> Data {
        let root: [String: Any] = ["version": 3, "world": ["clients": clients, "autoop": [String]()]]
        return try PropertyListSerialization.data(fromPropertyList: root, format: format, options: 0)
    }

    private func channel(_ name: String, autoJoin: Bool, type: Int = 0) -> [String: Any] {
        ["name": name, "auto_join": autoJoin, "type": type, "password": "", "mode": "+sn"]
    }

    @Test func readsServersLikeLimeChatSavesThem() throws {
        let data = try plist([
            [
                "name": "Rizon", "host": "irc.rizon.net", "port": 6667, "ssl": false, "clientID": "427F5BD4",
                "nick": "tmariaz", "realname": "", "auto_connect": true, "useSASL": false,
                "password": "",
                "channels": [channel("#one", autoJoin: true), channel("#python", autoJoin: false), channel("#citron", autoJoin: true)],
            ],
            [
                "name": "irc.libera.chat", "host": "irc.libera.chat", "port": 6697, "ssl": true,
                "nick": "tmariaz", "realname": "tmariaz", "auto_connect": false, "useSASL": true,
                "password": "", "nickPassword": "secret",
                "channels": [channel("#elixir", autoJoin: true)],
            ],
        ])
        let servers = try LimeChatImport.servers(fromPropertyList: data)
        #expect(servers.count == 2)

        let rizon = servers[0]
        #expect(rizon.name == "Rizon")
        #expect(rizon.host == "irc.rizon.net")
        #expect(rizon.port == 6667)
        #expect(rizon.useTLS == false)
        #expect(rizon.nickname == "tmariaz")
        #expect(rizon.autoConnect == true)
        #expect(rizon.useSASL == false)
        #expect(rizon.autoJoinChannels == ["#one", "#citron"])
        #expect(rizon.otherChannels == ["#python"])
        #expect(rizon.serverPassword == nil)
        #expect(rizon.nicknamePassword == nil)
        #expect(rizon.clientID == "427F5BD4")

        let libera = servers[1]
        #expect(libera.useTLS == true)
        #expect(libera.port == 6697)
        #expect(libera.realname == "tmariaz")
        #expect(libera.nicknamePassword == "secret")
        #expect(libera.autoJoinChannels == ["#elixir"])
    }

    @Test func readsBinaryPlists() throws {
        let data = try plist([["host": "irc.oftc.net", "nick": "me"]], format: .binary)
        let servers = try LimeChatImport.servers(fromPropertyList: data)
        #expect(servers.map(\.host) == ["irc.oftc.net"])
        // Missing values get sensible defaults; the name falls back to the host.
        #expect(servers[0].name == "irc.oftc.net")
        #expect(servers[0].port == 6667)
        #expect(servers[0].autoJoinChannels.isEmpty)
    }

    @Test func fixesChannelNamesAndSkipsPrivateChats() throws {
        let data = try plist([[
            "host": "irc.example.net",
            "channels": [channel("plain", autoJoin: true), channel("&local", autoJoin: true), channel("alice", autoJoin: true, type: 1), channel("", autoJoin: true)],
        ]])
        let server = try #require(try LimeChatImport.servers(fromPropertyList: data).first)
        #expect(server.autoJoinChannels == ["#plain", "&local"])
    }

    @Test func skipsServersWithoutHostAndBadPorts() throws {
        let data = try plist([["host": "  ", "nick": "x"], ["host": "irc.example.net", "port": 99999]])
        let servers = try LimeChatImport.servers(fromPropertyList: data)
        #expect(servers.count == 1)
        #expect(servers[0].port == 6667)
    }

    @Test func rejectsOtherFiles() throws {
        #expect(throws: LimeChatImport.ImportError.notLimeChatSettings) {
            try LimeChatImport.servers(fromPropertyList: Data("not a plist".utf8))
        }
        let other = try PropertyListSerialization.data(fromPropertyList: ["something": "else"], format: .xml, options: 0)
        #expect(throws: LimeChatImport.ImportError.notLimeChatSettings) {
            try LimeChatImport.servers(fromPropertyList: other)
        }
    }

    @Test func readsServerDetails() throws {
        var keyed = channel("#secret", autoJoin: true)
        keyed["password"] = "opensesame"
        let data = try plist([[
            "host": "irc.rizon.net", "nick": "tmariaz", "username": "tm",
            "alt_nicks": ["tmariaz_", "tm2"], "leaving_comment": "Leaving...",
            "login_commands": ["/mode tmariaz +x", ""], "invisible": true, "fallback_encoding": 1251,
            "ignores": ["spammer", ["nick": "bot*", "text": ""]],
            "channels": [keyed, channel("#open", autoJoin: true)],
        ]])
        let server = try #require(try LimeChatImport.servers(fromPropertyList: data).first)
        #expect(server.username == "tm")
        #expect(server.alternateNicknames == ["tmariaz_", "tm2"])
        #expect(server.leavingComment == "Leaving...")
        #expect(server.loginCommands == ["/mode tmariaz +x"])
        #expect(server.invisible)
        #expect(server.channelKeys == ["#secret": "opensesame"])
        #expect(server.fallbackEncoding == 1251)
        #expect(server.ignores == ["spammer!*@*", "bot*!*@*"])
    }

    @Test func suggestsTLSOnlyForKnownNetworks() {
        #expect(LimeChatImport.secureUpgrade(host: "irc.rizon.net", useTLS: false) == 6697)
        #expect(LimeChatImport.secureUpgrade(host: "IRC.Libera.Chat", useTLS: false) == 6697)
        #expect(LimeChatImport.secureUpgrade(host: "libera.chat", useTLS: false) == 6697)
        #expect(LimeChatImport.secureUpgrade(host: "irc.rizon.net", useTLS: true) == nil)
        #expect(LimeChatImport.secureUpgrade(host: "irc.example.net", useTLS: false) == nil)
        // A look-alike name isn't a match.
        #expect(LimeChatImport.secureUpgrade(host: "notrizon.net", useTLS: false) == nil)
    }

    @Test func keychainNamesFollowLimeChat() {
        let accounts = LimeChatImport.keychainAccounts(clientID: "ABC")
        #expect(accounts.nickname == ["ABC_nickservPassword"])
        #expect(accounts.server.contains("ABC_password"))
        #expect(LimeChatImport.keychainAccounts(clientID: "").nickname.isEmpty)
    }

    @Test func readsEventSounds() throws {
        // As found in a real LimeChat preferences file.
        let root: [String: Any] = [
            "eventLoginSound": "Beep", "eventNewtalkSound": "Blow",
            "eventTalkTextSound": "Bottle", "eventTalkNoticeSound": "Frog",
            "eventHighlightGrowl": false, "eventKickedSound": "-",
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: root, format: .xml, options: 0)
        let events = LimeChatEventSettings.read(fromPropertyList: data)
        #expect(events.sounds["loggedIn"] == "Beep")
        #expect(events.sounds["newPrivateMessage"] == "Blow")
        #expect(events.sounds["privateMessage"] == "Bottle")
        #expect(events.sounds["privateNotice"] == "Frog")
        #expect(events.sounds["kicked"] == "")
        #expect(events.notify["highlight"] == false)
        #expect(events.count == 6)
        #expect(LimeChatEventSettings.read(fromPropertyList: Data("x".utf8)).isEmpty)
    }

    @Test func looksInTheUsualPlaces() {
        let files = LimeChatImport.preferenceFiles(home: URL(filePath: "/Users/me"))
        #expect(files.first?.path(percentEncoded: false) == "/Users/me/Library/Preferences/net.limechat.LimeChat-AppStore.plist")
        #expect(files.count == 3)
    }
}
