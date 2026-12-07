import Foundation
import IRCKit
import Testing
@testable import SessionKit

@Suite("Ignore list and highlight words")
struct IgnoreAndHighlightTests {
    private func source(_ raw: String) -> IRCSource { IRCSource(raw) }

    @Test func masksAreNormalised() {
        #expect(IgnoreMask.normalize("bob") == "bob!*@*")
        #expect(IgnoreMask.normalize("*@bad.host") == "*!*@bad.host")
        #expect(IgnoreMask.normalize("bob!*") == "bob!*@*")
        #expect(IgnoreMask.normalize("a!b@c") == "a!b@c")
        #expect(IgnoreMask.normalize("  ") == "")
    }

    @Test func masksMatchWithWildcardsIgnoringCase() {
        let bob = source("Bob!~bob@spam.example.net")
        #expect(IgnoreMask.matches("bob", source: bob))
        #expect(IgnoreMask.matches("*!*@*.example.net", source: bob))
        #expect(IgnoreMask.matches("b?b!*@*", source: bob))
        #expect(!IgnoreMask.matches("bobby", source: bob))
        #expect(!IgnoreMask.matches("*!*@other.net", source: bob))
    }

    @Test func ignoredPeopleAreHidden() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h JOIN #c")))
        state.ignoreMasks = ["spammer"]
        state.apply(.message(try! IRCMessage(parsing: ":Spammer!s@h PRIVMSG #c :buy now")))
        state.apply(.message(try! IRCMessage(parsing: ":spammer!s@h PRIVMSG me :hello")))
        state.apply(.message(try! IRCMessage(parsing: ":friend!f@h PRIVMSG #c :hi")))
        let texts = state.buffers.flatMap(\.lines).map(\.text)
        #expect(!texts.contains("buy now"))
        #expect(!texts.contains("hello"))
        #expect(texts.contains("hi"))
        #expect(state.buffer(id: "spammer") == nil)
    }

    @Test func highlightWordsActLikeYourNickname() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h JOIN #c")))
        state.highlightWords = ["Citron", "release notes"]
        state.apply(.message(try! IRCMessage(parsing: ":a!a@h PRIVMSG #c :I love citron!")))
        state.apply(.message(try! IRCMessage(parsing: ":a!a@h PRIVMSG #c :where are the Release Notes?")))
        state.apply(.message(try! IRCMessage(parsing: ":a!a@h PRIVMSG #c :citronella is not it")))
        let lines = state.buffer(id: "#c")?.lines.filter { $0.kind == .message } ?? []
        #expect(lines.map(\.isHighlight) == [true, true, false])
    }

    @Test func ownCTCPIsNotShownAsARequest() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h PRIVMSG #c :\u{1}VERSION\u{1}")))
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h NOTICE bob :\u{1}VERSION Citron\u{1}")))
        let texts = state.buffers[0].lines.map(\.text)
        #expect(texts.contains("You sent CTCP VERSION to #c."))
        #expect(!texts.contains { $0.contains("request from me") || $0.contains("reply from me") })
    }

    @Test func ignoreCommands() {
        #expect(InputParser.parse("/ignore", target: "#c", isChannel: true) == .ignore(nil))
        #expect(InputParser.parse("/ignore bob", target: "#c", isChannel: true) == .ignore("bob"))
        #expect(InputParser.parse("/unignore bob", target: "#c", isChannel: true) == .unignore("bob"))
        if case .error = InputParser.parse("/unignore", target: "#c", isChannel: true) {} else {
            Issue.record("expected usage error")
        }
    }
}
