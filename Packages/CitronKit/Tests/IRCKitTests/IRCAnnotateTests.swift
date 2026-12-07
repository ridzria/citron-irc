import Testing
@testable import IRCKit

@Suite("Live formatting (annotate)")
struct IRCAnnotateTests {
    @Test func codesAndTextKeepTheirPositions() {
        let runs = IRCFormatting.annotate("a\u{02}bold\u{02}c")
        #expect(runs.map(\.isCode) == [false, true, false, true, false])
        #expect(runs.map(\.location) == [0, 1, 2, 6, 7])
        #expect(runs.map(\.length) == [1, 1, 4, 1, 1])
        #expect(runs[2].style.bold)
        #expect(!runs[4].style.bold)
    }

    @Test func colourCodeIncludesItsDigits() {
        let runs = IRCFormatting.annotate("\u{03}4,8hot\u{03} cold")
        #expect(runs[0].isCode && runs[0].length == 4) // ^C 4 , 8
        #expect(runs[1].style.foreground == .palette(4))
        #expect(runs[1].style.background == .palette(8))
        #expect(runs[2].isCode && runs[2].length == 1)
        #expect(runs[3].style.foreground == nil)
    }

    @Test func coversTheWholeStringInUTF16() {
        let text = "🍋 \u{1D}ital\u{1D} é"
        let runs = IRCFormatting.annotate(text)
        let total = runs.reduce(0) { $0 + $1.length }
        #expect(total == text.utf16.count)
        // Runs follow each other without gaps.
        for (a, b) in zip(runs, runs.dropFirst()) {
            #expect(a.location + a.length == b.location)
        }
        #expect(IRCFormatting.annotate("").isEmpty)
    }

    @Test func sixteenColourNames() {
        #expect(IRCFormatting.colorNames.count == 16)
        #expect(IRCFormatting.colorNames[4] == "Red")
    }
}
