import Foundation
import Testing
import IRCKit
@testable import SessionKit

private func lines(_ command: InputCommand?) -> [String] {
    guard case .send(let messages) = command else { return [] }
    return messages.map(\.serialized)
}

private func inChannel(_ input: String) -> InputCommand? {
    InputParser.parse(input, target: "#citron", isChannel: true)
}

@Suite("mIRC commands")
struct MircCommandTests {
    @Test func queryWithMessageOpensAndSends() {
        #expect(InputParser.parse("/query Zoe hi there", target: nil, isChannel: false)
            == .openQuery("Zoe", messages: [IRCMessage(command: "PRIVMSG", params: ["Zoe", "hi there"])]))
        #expect(InputParser.parse("/privmsg Zoe hi", target: nil, isChannel: false)
            == .openQuery("Zoe", messages: [IRCMessage(command: "PRIVMSG", params: ["Zoe", "hi"])]))
        #expect(lines(InputParser.parse("/privmsg #c hello", target: nil, isChannel: false)) == ["PRIVMSG #c hello"])
    }

    @Test func kickUsesCurrentChannel() {
        #expect(lines(inChannel("/kick spammer")) == ["KICK #citron spammer"])
        #expect(lines(inChannel("/kick spammer go away")) == ["KICK #citron spammer :go away"])
        #expect(lines(inChannel("/kick #other spammer")) == ["KICK #other spammer"])
    }

    @Test func kickbanBanUnban() {
        #expect(lines(inChannel("/kickban spammer bye")) == ["MODE #citron +b spammer!*@*", "KICK #citron spammer bye"])
        #expect(lines(inChannel("/ban *!*@bad.host")) == ["MODE #citron +b *!*@bad.host"])
        #expect(lines(inChannel("/unban spammer")) == ["MODE #citron -b spammer!*@*"])
    }

    @Test func opVoiceShortcuts() {
        #expect(lines(inChannel("/op alice")) == ["MODE #citron +o alice"])
        #expect(lines(inChannel("/deop alice bob")) == ["MODE #citron -oo alice bob"])
        #expect(lines(inChannel("/voice a b c d")) == ["MODE #citron +vvv a b c", "MODE #citron +v d"])
        #expect(lines(inChannel("/devoice a")) == ["MODE #citron -v a"])
        guard case .error = InputParser.parse("/op alice", target: nil, isChannel: false) else {
            Issue.record("expected error outside a channel")
            return
        }
    }

    @Test func inviteAndMode() {
        #expect(lines(inChannel("/invite Zoe")) == ["INVITE Zoe #citron"])
        #expect(lines(inChannel("/invite Zoe #other")) == ["INVITE Zoe #other"])
        #expect(lines(inChannel("/mode +m")) == ["MODE #citron +m"])
        #expect(lines(inChannel("/mode")) == ["MODE #citron"])
        #expect(lines(inChannel("/mode me +i")) == ["MODE me +i"])
    }

    @Test func cycleServicesCtcp() {
        #expect(lines(inChannel("/cycle")) == ["PART #citron", "JOIN #citron"])
        #expect(lines(inChannel("/ns identify secret")) == ["PRIVMSG NickServ :identify secret"])
        #expect(lines(inChannel("/cs op #citron")) == ["PRIVMSG ChanServ :op #citron"])
        #expect(lines(inChannel("/ctcp Zoe version")) == ["PRIVMSG Zoe \u{1}VERSION\u{1}"])
        let ping = lines(inChannel("/ctcp Zoe ping")).first ?? ""
        #expect(ping.hasPrefix("PRIVMSG Zoe :\u{1}PING "))
    }

    @Test func windowCommands() {
        #expect(inChannel("/clear") == .clear)
        #expect(inChannel("/close") == .close)
        #expect(inChannel("/help") == .help)
        #expect(InputParser.helpLines.count > 10)
    }
}

@Suite("CTCP replies")
struct CTCPReplyTests {
    private func registeredCore() -> SessionCore {
        var core = SessionCore(config: IRCServerConfig(host: "h", nickname: "me", clientVersion: "Citron 0.1"))
        _ = core.start()
        _ = core.handle(try! IRCMessage(parsing: ":s 001 me :Welcome"))
        return core
    }

    @Test func repliesToVersionAndPing() {
        var core = registeredCore()
        let start = Date(timeIntervalSince1970: 1_000_000)
        let version = core.handle(try! IRCMessage(parsing: ":Zoe!z@h PRIVMSG me :\u{1}VERSION\u{1}"), now: start)
        #expect(version.send.map(\.serialized) == ["NOTICE Zoe :\u{1}VERSION Citron 0.1 (macOS) — https://github.com/ridzria/citron-irc\u{1}"])
        let ping = core.handle(try! IRCMessage(parsing: ":Zoe!z@h PRIVMSG me :\u{1}PING 12345\u{1}"), now: start + 3)
        #expect(ping.send.map(\.serialized) == ["NOTICE Zoe :\u{1}PING 12345\u{1}"])
    }

    @Test func throttlesFloods() {
        var core = registeredCore()
        let start = Date(timeIntervalSince1970: 1_000_000)
        #expect(core.handle(try! IRCMessage(parsing: ":Zoe!z@h PRIVMSG me :\u{1}VERSION\u{1}"), now: start).send.count == 1)
        #expect(core.handle(try! IRCMessage(parsing: ":Zoe!z@h PRIVMSG me :\u{1}VERSION\u{1}"), now: start + 1).send.isEmpty)
    }

    @Test func ignoresActionsUnknownAndSelf() {
        var core = registeredCore()
        #expect(core.handle(try! IRCMessage(parsing: ":Zoe!z@h PRIVMSG #c :\u{1}ACTION waves\u{1}")).send.isEmpty)
        #expect(core.handle(try! IRCMessage(parsing: ":Zoe!z@h PRIVMSG me :\u{1}FINGER\u{1}")).send.isEmpty)
        #expect(core.handle(try! IRCMessage(parsing: ":me!m@h PRIVMSG Zoe :\u{1}VERSION\u{1}")).send.isEmpty)
        #expect(core.handle(try! IRCMessage(parsing: ":Zoe!z@h PRIVMSG me :plain")).send.isEmpty)
    }
}

@Suite("Input history")
struct InputHistoryTests {
    @Test func upAndDownWithDraft() {
        var history = InputHistory()
        history.add("one")
        history.add("two")
        #expect(history.previous(current: "draft") == "two")
        #expect(history.previous(current: "ignored") == "one")
        #expect(history.previous(current: "ignored") == nil)
        #expect(history.next() == "two")
        #expect(history.next() == "draft")
        #expect(history.next() == nil)
    }

    @Test func skipsBlanksAndRepeats() {
        var history = InputHistory()
        history.add("same")
        history.add("same")
        history.add("   ")
        #expect(history.entries == ["same"])
    }

    @Test func keepsTheLast100() {
        var history = InputHistory()
        for number in 1...150 { history.add("line \(number)") }
        #expect(history.entries.count == InputHistory.limit)
        #expect(history.entries.first == "line 51")
    }
}

@Suite("Nick completion")
struct NickCompleterTests {
    let candidates = ["alice", "Alfred", "bob", "#citron"]

    @Test func completesAtLineStartWithColon() {
        var completer = NickCompleter()
        #expect(completer.complete("bo", candidates: candidates) == "bob: ")
    }

    @Test func completesMidLineWithSpace() {
        var completer = NickCompleter()
        #expect(completer.complete("thanks BO", candidates: candidates) == "thanks bob ")
        #expect(completer.complete("join #ci", candidates: candidates) == "join #citron ")
    }

    @Test func tabAgainCycles() {
        var completer = NickCompleter()
        let first = completer.complete("al", candidates: candidates)
        #expect(first == "Alfred: ")
        #expect(completer.complete("Alfred: ", candidates: candidates) == "alice: ")
        #expect(completer.complete("alice: ", candidates: candidates) == "Alfred: ")
    }

    @Test func noMatch() {
        var completer = NickCompleter()
        #expect(completer.complete("zz", candidates: candidates) == nil)
        #expect(completer.complete("hello ", candidates: candidates) == nil)
    }
}
