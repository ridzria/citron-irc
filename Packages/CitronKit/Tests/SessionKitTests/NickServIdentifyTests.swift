import Foundation
import Testing
import IRCKit
@testable import SessionKit

private func line(_ text: String) -> IRCMessage {
    try! IRCMessage(parsing: text)
}

@Suite("NickServ IDENTIFY")
struct NickServIdentifyTests {
    private func config(sasl: Bool) -> IRCServerConfig {
        IRCServerConfig(
            host: "irc.rizon.net",
            nickname: "me",
            sasl: sasl ? SASLCredentials(account: "me", password: "pw") : nil,
            nickServPassword: "pw",
            autojoin: ["#c"]
        )
    }

    @Test func identifiesAfterWelcomeWithoutSASL() {
        var core = SessionCore(config: config(sasl: false))
        _ = core.start()
        _ = core.handle(line(":s CAP * LS :server-time"))
        _ = core.handle(line(":s CAP * ACK :server-time"))
        let welcome = core.handle(line(":s 001 me :Welcome"))
        // Channels wait until NickServ has accepted the password.
        #expect(welcome.send.map(\.serialized) == ["PRIVMSG NickServ :IDENTIFY pw"])
        #expect(core.isWaitingForIdentify)
    }

    @Test func identifiesWhenServerHasNoSASL() {
        var core = SessionCore(config: config(sasl: true))
        _ = core.start()
        _ = core.handle(line(":s CAP * LS :server-time"))
        _ = core.handle(line(":s CAP * ACK :server-time"))
        #expect(core.handle(line(":s 001 me :Welcome")).send.first?.serialized == "PRIVMSG NickServ :IDENTIFY pw")
    }

    @Test func noIdentifyAfterSASLSuccess() {
        var core = SessionCore(config: config(sasl: true))
        _ = core.start()
        _ = core.handle(line(":s CAP * LS :sasl"))
        _ = core.handle(line(":s CAP * ACK :sasl"))
        _ = core.handle(line("AUTHENTICATE +"))
        _ = core.handle(line(":s 903 me :SASL authentication successful"))
        #expect(core.isLoggedInWithSASL)
        #expect(core.handle(line(":s 001 me :Welcome")).send.map(\.serialized) == ["JOIN #c"])
    }

    @Test func identifiesAfterSASLFailure() {
        var core = SessionCore(config: config(sasl: true))
        _ = core.start()
        _ = core.handle(line(":s CAP * LS :sasl"))
        _ = core.handle(line(":s CAP * ACK :sasl"))
        _ = core.handle(line(":s 904 me :SASL authentication failed"))
        #expect(core.handle(line(":s 001 me :Welcome")).send.first?.serialized == "PRIVMSG NickServ :IDENTIFY pw")
    }

    @Test func joinsWhenNickServAcceptsOnRizon() {
        var core = SessionCore(config: config(sasl: false))
        _ = core.start()
        _ = core.handle(line(":s 001 me :Welcome"))
        // Unrelated NickServ notices don't release the joins.
        #expect(core.handle(line(":NickServ!s@rizon.net NOTICE me :This nickname is registered and protected.")).send.isEmpty)
        let accepted = core.handle(line(":me MODE me :+r"))
        #expect(accepted.send.map(\.serialized) == ["JOIN #c"])
        #expect(accepted.events == [.readyToJoin])
        #expect(!core.isWaitingForIdentify)
        // Only once.
        #expect(core.handle(line(":NickServ!s@rizon.net NOTICE me :Password accepted - you are now recognized.")).send.isEmpty)
    }

    @Test func joinsOnNickServNoticeOrLoggedIn() {
        var core = SessionCore(config: config(sasl: false))
        _ = core.start()
        _ = core.handle(line(":s 001 me :Welcome"))
        #expect(core.handle(line(":NickServ!NickServ@services. NOTICE me :You are now identified for me.")).send.map(\.serialized) == ["JOIN #c"])

        var libera = SessionCore(config: config(sasl: false))
        _ = libera.start()
        _ = libera.handle(line(":s 001 me :Welcome"))
        #expect(libera.handle(line(":s 900 me me!u@h me :You are now logged in as me")).send.map(\.serialized) == ["JOIN #c"])
    }

    @Test func joinsAnywayAfterWrongPasswordOrTimeout() {
        var core = SessionCore(config: config(sasl: false))
        _ = core.start()
        _ = core.handle(line(":s 001 me :Welcome"))
        #expect(core.handle(line(":NickServ!s@h NOTICE me :Invalid password for me.")).send.map(\.serialized) == ["JOIN #c"])

        let start = Date(timeIntervalSince1970: 1000)
        var slow = SessionCore(config: config(sasl: false))
        _ = slow.start()
        _ = slow.handle(line(":s 001 me :Welcome"), now: start)
        #expect(slow.checkIdentifyTimeout(now: start.addingTimeInterval(2)).send.isEmpty)
        let late = slow.checkIdentifyTimeout(now: start.addingTimeInterval(SessionCore.identifyWait))
        #expect(late.send.map(\.serialized) == ["JOIN #c"])
        #expect(late.events == [.readyToJoin])
    }

    @Test func noPasswordNoIdentify() {
        var core = SessionCore(config: IRCServerConfig(host: "h", nickname: "me"))
        _ = core.start()
        #expect(core.handle(line(":s 001 me :Welcome")).send.isEmpty)
    }
}
