import Testing
@testable import IRCKit

@Suite("mIRC formatting")
struct IRCFormattingTests {
    @Test func plainTextIsOneRun() {
        #expect(IRCFormatting.parse("hello") == [IRCStyledRun(text: "hello", style: IRCTextStyle())])
        #expect(IRCFormatting.parse("").isEmpty)
    }

    @Test func boldToggles() {
        let runs = IRCFormatting.parse("a\u{02}b\u{02}c")
        #expect(runs.map(\.text) == ["a", "b", "c"])
        #expect(runs.map(\.style.bold) == [false, true, false])
    }

    @Test func colours() {
        let runs = IRCFormatting.parse("\u{03}4red\u{03}12,1blue on black\u{03} plain")
        #expect(runs.map(\.text) == ["red", "blue on black", " plain"])
        #expect(runs[0].style.foreground == .palette(4))
        #expect(runs[0].style.background == nil)
        #expect(runs[1].style.foreground == .palette(12))
        #expect(runs[1].style.background == .palette(1))
        #expect(runs[2].style.foreground == nil)
    }

    @Test func colourTakesAtMostTwoDigits() {
        let runs = IRCFormatting.parse("\u{03}045 apples")
        #expect(runs.first?.style.foreground == .palette(4))
        #expect(runs.first?.text == "5 apples")
    }

    @Test func commaWithoutDigitIsText() {
        let runs = IRCFormatting.parse("\u{03}4,hi")
        #expect(runs.first?.text == ",hi")
        #expect(runs.first?.style.background == nil)
    }

    @Test func hexColour() {
        let runs = IRCFormatting.parse("\u{04}FF8800orange")
        #expect(runs.first?.style.foreground == .rgb(0xFF8800))
        #expect(runs.first?.text == "orange")
    }

    @Test func resetClearsEverything() {
        let runs = IRCFormatting.parse("\u{02}\u{1D}\u{03}3styled\u{0F}normal")
        #expect(runs.last?.text == "normal")
        #expect(runs.last?.style == IRCTextStyle())
        #expect(runs.first?.style.bold == true)
        #expect(runs.first?.style.italic == true)
    }

    @Test func strip() {
        #expect(IRCFormatting.strip("\u{02}bold\u{02} \u{03}4,1red\u{0F} \u{1F}under") == "bold red under")
        #expect(IRCFormatting.strip("no codes 🍋") == "no codes 🍋")
    }
}
