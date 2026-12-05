import Testing
import IRCKit
@testable import SessionKit

private func lines(_ command: InputCommand?) -> [String] {
    guard case .send(let messages) = command else { return [] }
    return messages.map(\.serialized)
}

@Suite("Input parser")
struct InputParserTests {
    @Test func plainTextGoesToTarget() {
        #expect(lines(InputParser.parse("hello there", target: "#citron", isChannel: true)) == ["PRIVMSG #citron :hello there"])
        #expect(InputParser.parse("   ", target: "#citron", isChannel: true) == nil)
    }

    @Test func plainTextInServerWindowIsAnError() {
        guard case .error = InputParser.parse("hello", target: nil, isChannel: false) else {
            Issue.record("expected error")
            return
        }
    }

    @Test func doubleSlashSendsLiteral() {
        #expect(lines(InputParser.parse("//not a command", target: "#c", isChannel: true)) == ["PRIVMSG #c :/not a command"])
    }

    @Test func join() {
        #expect(lines(InputParser.parse("/join #citron", target: nil, isChannel: false)) == ["JOIN #citron"])
        #expect(lines(InputParser.parse("/j citron,#swift", target: nil, isChannel: false)) == ["JOIN #citron,#swift"])
        #expect(lines(InputParser.parse("/join #secret key123", target: nil, isChannel: false)) == ["JOIN #secret key123"])
    }

    @Test func part() {
        #expect(lines(InputParser.parse("/part", target: "#citron", isChannel: true)) == ["PART #citron"])
        #expect(lines(InputParser.parse("/part see you later", target: "#citron", isChannel: true)) == ["PART #citron :see you later"])
        #expect(lines(InputParser.parse("/part #other bye", target: "#citron", isChannel: true)) == ["PART #other bye"])
    }

    @Test func msgMeNoticeNick() {
        #expect(lines(InputParser.parse("/msg Zoe hi there", target: nil, isChannel: false)) == ["PRIVMSG Zoe :hi there"])
        #expect(lines(InputParser.parse("/me waves", target: "#c", isChannel: true)) == ["PRIVMSG #c :\u{1}ACTION waves\u{1}"])
        #expect(lines(InputParser.parse("/notice Zoe ping", target: nil, isChannel: false)) == ["NOTICE Zoe ping"])
        #expect(lines(InputParser.parse("/nick lime", target: nil, isChannel: false)) == ["NICK lime"])
    }

    @Test func topic() {
        #expect(lines(InputParser.parse("/topic", target: "#c", isChannel: true)) == ["TOPIC #c"])
        #expect(lines(InputParser.parse("/topic New topic here", target: "#c", isChannel: true)) == ["TOPIC #c :New topic here"])
    }

    @Test func queryQuitAndRaw() {
        #expect(InputParser.parse("/query Zoe", target: nil, isChannel: false) == .openQuery("Zoe", messages: []))
        #expect(InputParser.parse("/quit", target: nil, isChannel: false) == .disconnect(reason: nil))
        #expect(InputParser.parse("/quit gone fishing", target: nil, isChannel: false) == .disconnect(reason: "gone fishing"))
        #expect(lines(InputParser.parse("/mode #c +m", target: nil, isChannel: false)) == ["MODE #c +m"])
        #expect(lines(InputParser.parse("/raw PRIVMSG #c :hi", target: nil, isChannel: false)) == ["PRIVMSG #c hi"])
    }

    @Test func missingArgumentsGiveUsage() {
        for input in ["/join", "/msg Zoe", "/query", "/nick", "/whois"] {
            guard case .error = InputParser.parse(input, target: "#c", isChannel: true) else {
                Issue.record("expected usage error for \(input)")
                continue
            }
        }
    }

    @Test func longTextIsSplitAtSpaces() {
        let text = Array(repeating: "lemon", count: 100).joined(separator: " ") // 599 bytes
        let pieces = InputParser.split(text, maxBytes: 350)
        #expect(pieces.count == 2)
        #expect(pieces.allSatisfy { $0.utf8.count <= 350 })
        #expect(pieces.joined(separator: " ") == text)
    }

    @Test func longWordIsCutWithoutBreakingCharacters() {
        let word = String(repeating: "🍋", count: 100) // 4 bytes each
        let pieces = InputParser.split(word, maxBytes: 10)
        #expect(pieces.allSatisfy { $0.utf8.count <= 10 })
        #expect(pieces.joined() == word)
    }

    @Test func multiLinePasteSendsEachLine() {
        #expect(lines(InputParser.parse("one\ntwo\n\nthree", target: "#c", isChannel: true))
            == ["PRIVMSG #c one", "PRIVMSG #c two", "PRIVMSG #c three"])
    }
}
