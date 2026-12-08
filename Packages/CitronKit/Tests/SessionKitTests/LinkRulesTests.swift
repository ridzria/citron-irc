import Testing
@testable import SessionKit

@Suite struct LinkRulesTests {
    @Test func realLinks() {
        #expect(LinkRules.shouldLink("https://ridzria.github.io/citron-irc/"))
        #expect(LinkRules.shouldLink("irc://irc.libera.chat/citron"))
        #expect(LinkRules.shouldLink("www.example.com"))
        #expect(LinkRules.shouldLink("mailto:alice@example.com"))
    }

    @Test func ircThingsThatAreNotLinks() {
        #expect(!LinkRules.shouldLink("~alice@3B630E25.44F646EF.IP"))
        #expect(!LinkRules.shouldLink("alice@example.com"))
        #expect(!LinkRules.shouldLink("irc.losslessone.com"))
    }
}
