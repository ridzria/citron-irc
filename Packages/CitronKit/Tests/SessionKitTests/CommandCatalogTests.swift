import Testing
@testable import SessionKit

@Suite("Command catalog")
struct CommandCatalogTests {
    @Test func prefixMatchesNamesFirst() {
        #expect(CommandCatalog.matches("jo").map(\.name) == ["join"])
        #expect(CommandCatalog.matches("k").map(\.name) == ["kick", "kickban"])
        // "j" matches join by alias too, but only once.
        #expect(CommandCatalog.matches("j").filter { $0.name == "join" }.count == 1)
    }

    @Test func aliasesMatch() {
        #expect(CommandCatalog.matches("lea").map(\.name) == ["part"])
        #expect(CommandCatalog.info(for: "kb")?.name == "kickban")
        #expect(CommandCatalog.info(for: "JOIN")?.name == "join")
        #expect(CommandCatalog.info(for: "nonsense") == nil)
    }

    @Test func emptyPrefixListsEverything() {
        #expect(CommandCatalog.matches("").count == CommandCatalog.commands.count)
        #expect(Set(CommandCatalog.commands.map(\.name)).count == CommandCatalog.commands.count)
    }

    @Test func everyCatalogCommandIsHandledByTheParser() {
        // Known commands never fall through to "raw" with the command name as the IRC verb.
        for command in CommandCatalog.commands where !["raw", "list"].contains(command.name) {
            let result = InputParser.parse("/\(command.name) alice bob", target: "#c", isChannel: true)
            if case .send(let messages) = result {
                #expect(messages.first?.command != command.name.uppercased() || ["join", "part", "nick", "topic", "whois", "away", "invite", "kick", "mode", "notice"].contains(command.name),
                        "/\(command.name) fell through to raw")
            }
        }
    }

    @Test func helpListsEveryCommand() {
        #expect(InputParser.helpLines.count == CommandCatalog.commands.count + 4)
    }
}
