import Foundation
import Testing
import IRCKit
@testable import SessionKit

@Suite("Line buffer")
struct LineBufferTests {
    @Test func splitsCrlfAndLf() {
        var buffer = IRCLineBuffer()
        #expect(buffer.append(Data("PING :a\r\nPING :b\nPING".utf8)) == ["PING :a", "PING :b"])
        #expect(buffer.append(Data(" :c\r\n".utf8)) == ["PING :c"])
    }

    @Test func crlfSplitAcrossReads() {
        var buffer = IRCLineBuffer()
        #expect(buffer.append(Data("PING :a\r".utf8)).isEmpty)
        #expect(buffer.append(Data("\n".utf8)) == ["PING :a"])
    }

    @Test func emptyLinesAreSkipped() {
        var buffer = IRCLineBuffer()
        #expect(buffer.append(Data("\r\n\nPING :a\r\n\r\n".utf8)) == ["PING :a"])
    }

    @Test func utf8AndLatin1Fallback() {
        var buffer = IRCLineBuffer()
        #expect(buffer.append(Data("PRIVMSG #c :café 🍋\r\n".utf8)) == ["PRIVMSG #c :café 🍋"])
        let latin1: [UInt8] = Array("PRIVMSG #c :caf".utf8) + [0xE9, 0x0D, 0x0A]
        #expect(buffer.append(latin1) == ["PRIVMSG #c :café"])
    }

    @Test func oversizedPartialLineIsDropped() {
        var buffer = IRCLineBuffer()
        let huge = [UInt8](repeating: 0x41, count: IRCLineBuffer.maximumLineLength + 1)
        #expect(buffer.append(huge).isEmpty)
        #expect(buffer.append(Data("PING :ok\r\n".utf8)) == ["PING :ok"])
    }
}

@Suite("Wire encoding")
struct WireEncodingTests {
    @Test func appendsCrlf() {
        let message = IRCMessage(command: "PRIVMSG", params: ["#citron", "hello"])
        #expect(message.wireData == Data("PRIVMSG #citron hello\r\n".utf8))
    }

    @Test func stripsInjectedLineBreaks() {
        let message = IRCMessage(command: "PRIVMSG", params: ["#citron", "hi\r\nQUIT :bye\0"])
        #expect(message.wireData == Data("PRIVMSG #citron :hiQUIT :bye\r\n".utf8))
    }
}

@Suite("Reconnect")
struct ReconnectTests {
    @Test func backoffDoublesAndCaps() {
        let seconds = (1...11).map { IRCSession.reconnectDelay(forAttempt: $0).components.seconds }
        #expect(seconds == [2, 4, 8, 16, 32, 64, 128, 256, 300, 300, 300])
        #expect(IRCSession.reconnectDelay(forAttempt: 0) == .seconds(2))
    }
}
