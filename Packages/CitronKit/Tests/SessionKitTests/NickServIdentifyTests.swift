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
        #expect(welcome.send.map(\.serialized) == ["PRIVMSG NickServ :IDENTIFY pw", "JOIN #c"])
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

    @Test func noPasswordNoIdentify() {
        var core = SessionCore(config: IRCServerConfig(host: "h", nickname: "me"))
        _ = core.start()
        #expect(core.handle(line(":s 001 me :Welcome")).send.isEmpty)
    }
}
