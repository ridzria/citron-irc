import Foundation
import Testing
import IRCKit
@testable import SessionKit

private func line(_ text: String) -> IRCMessage {
    try! IRCMessage(parsing: text)
}

private func sent(_ output: SessionOutput) -> [String] {
    output.send.map(\.serialized)
}

private let baseConfig = IRCServerConfig(
    host: "irc.example.org",
    nickname: "citron",
    username: "citron",
    realname: "Citron User"
)

@Suite("Registration")
struct RegistrationTests {
    @Test func startSendsCapLsNickUser() {
        var core = SessionCore(config: baseConfig)
        #expect(sent(core.start()) == ["CAP LS 302", "NICK citron", "USER citron 0 * :Citron User"])
        #expect(core.phase == .negotiating)
    }

    @Test func serverPasswordGoesBeforeNick() {
        var config = baseConfig
        config.serverPassword = "hunter2"
        var core = SessionCore(config: config)
        #expect(sent(core.start()) == ["CAP LS 302", "PASS hunter2", "NICK citron", "USER citron 0 * :Citron User"])
    }

    @Test func welcomeRegistersAndAutojoins() {
        var config = baseConfig
        config.autojoin = ["#citron", "#swift"]
        var core = SessionCore(config: config)
        _ = core.start()
        let output = core.handle(line(":irc.example.org 001 citron :Welcome"))
        #expect(core.phase == .registered)
        #expect(output.events == [.registered(nickname: "citron"), .readyToJoin])
        #expect(sent(output) == ["JOIN #citron,#swift"])
    }

    @Test func joinPutsKeyedChannelsFirst() {
        let keys = ["#secret": "pw", "#empty": ""]
        #expect(SessionCore.joinMessage(["#a", "#Secret", "#empty"], keys: keys)?.serialized == "JOIN #Secret,#a,#empty pw")
        #expect(SessionCore.joinMessage(["#a", "#b"], keys: [:])?.serialized == "JOIN #a,#b")
        #expect(SessionCore.joinMessage([], keys: keys) == nil)

        var config = baseConfig
        config.autojoin = ["#open", "#secret"]
        config.autojoinKeys = keys
        var core = SessionCore(config: config)
        _ = core.start()
        #expect(sent(core.handle(line(":s 001 citron :Welcome"))) == ["JOIN #secret,#open pw"])
    }

    @Test func serverWithoutCapStillRegisters() {
        var core = SessionCore(config: baseConfig)
        _ = core.start()
        _ = core.handle(line(":old.example.org 421 citron CAP :Unknown command"))
        let output = core.handle(line(":old.example.org 001 citron :Welcome"))
        #expect(output.events == [.registered(nickname: "citron"), .readyToJoin])
    }

    @Test func nicknameInUseAppendsUnderscore() {
        var core = SessionCore(config: baseConfig)
        _ = core.start()
        #expect(sent(core.handle(line(":s 433 * citron :Nickname is already in use"))) == ["NICK citron_"])
        #expect(sent(core.handle(line(":s 433 * citron_ :Nickname is already in use"))) == ["NICK citron__"])
        #expect(core.nickname == "citron__")
    }

    @Test func nicknameInUseTriesAlternatesFirst() {
        var config = baseConfig
        config.alternateNicknames = ["lemon"]
        var core = SessionCore(config: config)
        _ = core.start()
        #expect(sent(core.handle(line(":s 433 * citron :in use"))) == ["NICK lemon"])
        #expect(sent(core.handle(line(":s 433 * lemon :in use"))) == ["NICK lemon_"])
    }

    @Test func nicknameRetriesGiveUpEventually() {
        var core = SessionCore(config: baseConfig)
        _ = core.start()
        var last = SessionOutput()
        for _ in 0...SessionCore.maximumNicknameRetries {
            last = core.handle(line(":s 433 * x :in use"))
        }
        #expect(last.send.isEmpty)
        #expect(last.events.count == 1)
        if case .fatal = last.events.first {} else { Issue.record("expected fatal event") }
    }

    @Test func nicknameInUseAfterRegistrationIsIgnored() {
        var core = SessionCore(config: baseConfig)
        _ = core.start()
        _ = core.handle(line(":s 001 citron :Welcome"))
        #expect(core.handle(line(":s 433 citron lemon :in use")) == SessionOutput())
    }

    @Test func ownNickChangeIsTracked() {
        var core = SessionCore(config: baseConfig)
        _ = core.start()
        _ = core.handle(line(":s 001 citron :Welcome"))
        let output = core.handle(line(":citron!c@host NICK :lime"))
        #expect(core.nickname == "lime")
        #expect(output.events == [.nicknameChanged("lime")])
        #expect(core.handle(line(":other!o@host NICK :x")).events.isEmpty)
    }

    @Test func pingGetsPong() {
        var core = SessionCore(config: baseConfig)
        #expect(sent(core.handle(line("PING :irc.example.org"))) == ["PONG irc.example.org"])
        #expect(sent(core.handle(line("PING :with spaces"))) == ["PONG :with spaces"])
    }
}

@Suite("Capability negotiation")
struct CapabilityTests {
    @Test func requestsOnlyWantedOfferedCaps() {
        var core = SessionCore(config: baseConfig)
        _ = core.start()
        let output = core.handle(line(":s CAP * LS :multi-prefix sasl=PLAIN,EXTERNAL server-time vendor/thing"))
        // No SASL credentials configured, so sasl is not requested.
        #expect(sent(output) == ["CAP REQ :server-time multi-prefix"])
        #expect(core.availableCapabilities["sasl"] == "PLAIN,EXTERNAL")
    }

    @Test func ackEndsNegotiation() {
        var core = SessionCore(config: baseConfig)
        _ = core.start()
        _ = core.handle(line(":s CAP * LS :server-time multi-prefix"))
        let output = core.handle(line(":s CAP * ACK :server-time multi-prefix"))
        #expect(sent(output) == ["CAP END"])
        #expect(core.enabledCapabilities == ["server-time", "multi-prefix"])
        #expect(output.events == [.capabilitiesChanged(["server-time", "multi-prefix"])])
        #expect(core.phase == .registering)
    }

    @Test func nakEndsNegotiation() {
        var core = SessionCore(config: baseConfig)
        _ = core.start()
        _ = core.handle(line(":s CAP * LS :server-time"))
        #expect(sent(core.handle(line(":s CAP * NAK :server-time"))) == ["CAP END"])
        #expect(core.enabledCapabilities.isEmpty)
    }

    @Test func multilineLsWaitsForLastLine() {
        var core = SessionCore(config: baseConfig)
        _ = core.start()
        #expect(core.handle(line(":s CAP * LS * :multi-prefix")).send.isEmpty)
        #expect(sent(core.handle(line(":s CAP * LS :server-time"))) == ["CAP REQ :server-time multi-prefix"])
    }

    @Test func nothingInCommonEndsImmediately() {
        var core = SessionCore(config: baseConfig)
        _ = core.start()
        #expect(sent(core.handle(line(":s CAP * LS :vendor/only"))) == ["CAP END"])
        #expect(sent(core.handle(line(":s CAP * LS :"))) == [])
    }

    @Test func capNewAndDelAfterRegistration() {
        var core = SessionCore(config: baseConfig)
        _ = core.start()
        _ = core.handle(line(":s CAP * LS :cap-notify server-time"))
        _ = core.handle(line(":s CAP * ACK :cap-notify server-time"))
        _ = core.handle(line(":s 001 citron :Welcome"))

        #expect(sent(core.handle(line(":s CAP citron NEW :away-notify sasl=PLAIN"))) == ["CAP REQ away-notify"])
        let ack = core.handle(line(":s CAP citron ACK :away-notify"))
        #expect(ack.send.isEmpty) // no CAP END after registration
        #expect(core.enabledCapabilities.contains("away-notify"))

        let del = core.handle(line(":s CAP citron DEL :server-time"))
        #expect(!core.enabledCapabilities.contains("server-time"))
        #expect(del.events == [.capabilitiesChanged(["cap-notify", "away-notify"])])
    }
}

@Suite("SASL")
struct SASLTests {
    private func saslConfig(required: Bool = false) -> IRCServerConfig {
        var config = baseConfig
        config.sasl = SASLCredentials(account: "alice", password: "secret", required: required)
        return config
    }

    @Test func successfulPlainLogin() {
        var core = SessionCore(config: saslConfig())
        _ = core.start()
        #expect(sent(core.handle(line(":s CAP * LS :sasl=PLAIN,EXTERNAL server-time"))) == ["CAP REQ :server-time sasl"])
        #expect(sent(core.handle(line(":s CAP * ACK :server-time sasl"))) == ["AUTHENTICATE PLAIN"])
        #expect(core.phase == .authenticating)
        #expect(sent(core.handle(line("AUTHENTICATE +"))) == ["AUTHENTICATE YWxpY2UAYWxpY2UAc2VjcmV0"])
        let loggedIn = core.handle(line(":s 900 citron citron!c@h alice :You are now logged in as alice"))
        #expect(loggedIn.events == [.saslSucceeded(account: "alice")])
        #expect(sent(core.handle(line(":s 903 citron :SASL authentication successful"))) == ["CAP END"])
        #expect(core.phase == .registering)
    }

    @Test func saslWithoutPlainIsNotRequested() {
        var core = SessionCore(config: saslConfig())
        _ = core.start()
        #expect(sent(core.handle(line(":s CAP * LS :sasl=EXTERNAL server-time"))) == ["CAP REQ server-time"])
    }

    @Test func saslWithoutMechanismListIsRequested() {
        var core = SessionCore(config: saslConfig())
        _ = core.start()
        #expect(sent(core.handle(line(":s CAP * LS :sasl"))) == ["CAP REQ sasl"])
    }

    @Test func failureContinuesWhenNotRequired() {
        var core = SessionCore(config: saslConfig())
        _ = core.start()
        _ = core.handle(line(":s CAP * LS :sasl"))
        _ = core.handle(line(":s CAP * ACK :sasl"))
        _ = core.handle(line("AUTHENTICATE +"))
        let output = core.handle(line(":s 904 citron :SASL authentication failed"))
        #expect(output.events == [.saslFailed(reason: "SASL authentication failed")])
        #expect(sent(output) == ["CAP END"])
    }

    @Test func failureIsFatalWhenRequired() {
        var core = SessionCore(config: saslConfig(required: true))
        _ = core.start()
        _ = core.handle(line(":s CAP * LS :sasl"))
        _ = core.handle(line(":s CAP * ACK :sasl"))
        let output = core.handle(line(":s 904 citron :SASL authentication failed"))
        #expect(output.send.isEmpty)
        #expect(output.events == [.fatal(reason: "SASL authentication failed: SASL authentication failed")])
    }

    @Test func payloadChunking() {
        #expect(SessionCore.saslPlainChunks(account: "alice", password: "secret") == ["YWxpY2UAYWxpY2UAc2VjcmV0"])

        // "a\0a\0" + 296 bytes = 300 bytes → exactly 400 base64 chars → needs a trailing "+".
        let exact = SessionCore.saslPlainChunks(account: "a", password: String(repeating: "x", count: 296))
        #expect(exact.count == 2)
        #expect(exact[0].count == 400)
        #expect(exact[1] == "+")

        let long = SessionCore.saslPlainChunks(account: "a", password: String(repeating: "x", count: 400))
        #expect(long.count == 2)
        #expect(long[0].count == 400)
        #expect(long[1].count < 400)
    }
}

@Suite("Refused connections")
struct RefusedConnectionTests {
    @Test func bannedNumericStopsReconnecting() {
        var core = SessionCore(config: baseConfig)
        _ = core.start()
        let output = core.handle(line(":calcium.libera.chat 465 citron :You are banned from this server- SASL authentication to a verified NickServ account is required."))
        #expect(output.events.contains { if case .fatal = $0 { return true } else { return false } })
        #expect(core.phase == .idle)
    }

    @Test func saslRequiredRefusalGetsSASLAdviceOnce() {
        var state = NetworkState(networkName: "Libera.Chat", nickname: "citron")
        state.apply(.connecting(attempt: 1))
        state.apply(.message(line(":calcium.libera.chat 465 citron :You are banned from this server- SASL authentication to a verified NickServ account is required.")))
        state.apply(.message(line("ERROR :Closing Link: 192.0.2.1 (K-Lined)")))
        let texts = state.buffer(id: NetworkState.serverBufferID)?.lines.map(\.text) ?? []
        #expect(texts.contains { $0.contains("Log in with SASL") })
        #expect(!texts.contains { $0.hasPrefix("The network has banned this connection") })
    }
}
