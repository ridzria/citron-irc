import Foundation
import Testing
@testable import IRCKit

@Suite("Parsing")
struct IRCMessageParsingTests {
    @Test func commandOnly() throws {
        let message = try IRCMessage(parsing: "QUIT")
        #expect(message.command == "QUIT")
        #expect(message.params.isEmpty)
        #expect(message.source == nil)
        #expect(message.tags.isEmpty)
    }

    @Test func pingWithTrailing() throws {
        let message = try IRCMessage(parsing: "PING :irc.example.com")
        #expect(message.command == "PING")
        #expect(message.params == ["irc.example.com"])
    }

    @Test func privmsgWithSource() throws {
        let message = try IRCMessage(parsing: ":alice!~al@example.org PRIVMSG #citron :Hello there, world")
        #expect(message.source?.nick == "alice")
        #expect(message.source?.user == "~al")
        #expect(message.source?.host == "example.org")
        #expect(message.command == "PRIVMSG")
        #expect(message.params == ["#citron", "Hello there, world"])
    }

    @Test func numericWithMiddleParams() throws {
        let message = try IRCMessage(parsing: ":irc.libera.chat 001 citron :Welcome to Libera.Chat")
        #expect(message.command == "001")
        #expect(message.source?.isServer == true)
        #expect(message.params == ["citron", "Welcome to Libera.Chat"])
    }

    @Test func trailingKeepsColonsAndSpaces() throws {
        let message = try IRCMessage(parsing: "PRIVMSG #chan :: smile :) and  two spaces ")
        #expect(message.params == ["#chan", ": smile :) and  two spaces "])
    }

    @Test func emptyTrailing() throws {
        let message = try IRCMessage(parsing: "PRIVMSG #chan :")
        #expect(message.params == ["#chan", ""])
    }

    @Test func extraSpacesBetweenParts() throws {
        let message = try IRCMessage(parsing: ":nick!u@h   JOIN    #chan   ")
        #expect(message.command == "JOIN")
        #expect(message.params == ["#chan"])
    }

    @Test func lineEndingsAreStripped() throws {
        #expect(try IRCMessage(parsing: "PING :x\r\n").params == ["x"])
        #expect(try IRCMessage(parsing: "PING :x\n").params == ["x"])
    }

    @Test func commandIsUppercased() throws {
        #expect(try IRCMessage(parsing: "privmsg #a :b").command == "PRIVMSG")
    }

    @Test func emptyLineThrows() {
        #expect(throws: IRCParseError.empty) { try IRCMessage(parsing: "") }
        #expect(throws: IRCParseError.empty) { try IRCMessage(parsing: "\r\n") }
    }

    @Test func missingCommandThrows() {
        #expect(throws: IRCParseError.missingCommand) { try IRCMessage(parsing: ":nick!u@h") }
        #expect(throws: IRCParseError.missingCommand) { try IRCMessage(parsing: "@a=b") }
    }
}

@Suite("IRCv3 tags")
struct IRCMessageTagTests {
    @Test func tagsWithAndWithoutValues() throws {
        let message = try IRCMessage(parsing: "@id=123;+example.com/flag;empty= :n!u@h PRIVMSG #c :hi")
        #expect(message.tags["id"] == "123")
        #expect(message.tags["+example.com/flag"] == "")
        #expect(message.tags["empty"] == "")
        #expect(message.command == "PRIVMSG")
    }

    @Test func tagValueUnescaping() throws {
        let message = try IRCMessage(parsing: #"@a=semi\:colon;b=a\sspace;c=back\\slash;d=cr\rlf\n;e=unknown\x;f=trailing\ PING"#)
        #expect(message.tags["a"] == "semi;colon")
        #expect(message.tags["b"] == "a space")
        #expect(message.tags["c"] == #"back\slash"#)
        #expect(message.tags["d"] == "cr\rlf\n")
        #expect(message.tags["e"] == "unknownx")
        #expect(message.tags["f"] == "trailing")
    }

    @Test func duplicateTagLastWins() throws {
        #expect(try IRCMessage(parsing: "@a=1;a=2 PING").tags["a"] == "2")
    }

    @Test(arguments: ["plain", "with space", "semi;colon", #"back\slash"#, "line\r\nbreak", ""])
    func escapeRoundTrip(_ value: String) {
        let escaped = IRCMessage.escapeTagValue(value)
        #expect(!escaped.contains(" "))
        #expect(!escaped.contains(";"))
        #expect(IRCMessage.unescapeTagValue(Substring(escaped)) == value)
    }

    @Test func serverTime() throws {
        let message = try IRCMessage(parsing: "@time=2026-12-02T04:40:00.000Z :n!u@h PRIVMSG #c :hi")
        let date = try #require(message.serverTime)
        #expect(abs(date.timeIntervalSince1970 - 1_796_186_400) < 0.001)
    }

    @Test func serverTimeWithoutFractionalSeconds() throws {
        let message = try IRCMessage(parsing: "@time=2026-12-02T04:40:00Z PING")
        #expect(message.serverTime?.timeIntervalSince1970 == 1_796_186_400)
    }
}

@Suite("Source")
struct IRCSourceTests {
    @Test func fullMask() {
        let source = IRCSource("nick!user@host.example")
        #expect(source.nick == "nick")
        #expect(source.user == "user")
        #expect(source.host == "host.example")
        #expect(!source.isServer)
    }

    @Test func nickAndHostOnly() {
        let source = IRCSource("nick@127.0.0.1")
        #expect(source.nick == "nick")
        #expect(source.user == nil)
        #expect(source.host == "127.0.0.1")
    }

    @Test func serverName() {
        let source = IRCSource("irc.libera.chat")
        #expect(source.nick == "irc.libera.chat")
        #expect(source.isServer)
    }
}

@Suite("Serialization")
struct IRCMessageSerializationTests {
    @Test(arguments: [
        "QUIT",
        "PING irc.example.com",
        "PRIVMSG #citron :hello world",
        ":nick!u@h JOIN #chan",
        "PRIVMSG #chan :",
        "PRIVMSG #chan ::)",
        #"@a=1;b=x\sy :n!u@h PRIVMSG #c :hi there"#,
        "@+draft/reply=abc;flag CAP REQ :server-time message-tags",
    ])
    func roundTrip(_ line: String) throws {
        #expect(try IRCMessage(parsing: line).serialized == line)
    }

    @Test func buildsOutgoingMessage() {
        let message = IRCMessage(command: "privmsg", params: ["#citron", "Hello from Citron"])
        #expect(message.serialized == "PRIVMSG #citron :Hello from Citron")
    }
}
