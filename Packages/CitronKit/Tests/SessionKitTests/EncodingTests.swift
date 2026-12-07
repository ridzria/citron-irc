import Foundation
import Testing
@testable import SessionKit

@Suite("Fallback encoding")
struct EncodingTests {
    @Test func utf8AlwaysWins() {
        var buffer = IRCLineBuffer(fallbackEncoding: .windowsCP1251)
        #expect(buffer.append(Array("héllo ✓\r\n".utf8)) == ["héllo ✓"])
    }

    @Test func legacyLinesUseTheServersFallback() {
        // "Привет" in Windows-1251 isn't valid UTF-8.
        let cyrillic: [UInt8] = [0xCF, 0xF0, 0xE8, 0xE2, 0xE5, 0xF2, 0x0D, 0x0A]
        var russian = IRCLineBuffer(fallbackEncoding: .windowsCP1251)
        #expect(russian.append(cyrillic) == ["Привет"])

        // The default fallback is ISO Latin-1, as before.
        var western = IRCLineBuffer()
        #expect(western.append([0x63, 0x61, 0x66, 0xE9, 0x0A]) == ["café"])
    }

    @Test func configDefaults() {
        let config = IRCServerConfig(host: "h", nickname: "n")
        #expect(config.proxy == .system)
        #expect(config.allowInvalidCertificates == false)
        #expect(config.fallbackEncoding == String.Encoding.isoLatin1.rawValue)
    }
}
