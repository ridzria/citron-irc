import Foundation
import IRCKit
import Testing
@testable import SessionKit

@Suite("Away status")
struct AwayTests {
    private func joined() -> NetworkState {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h JOIN #c")))
        state.apply(.message(try! IRCMessage(parsing: ":s 353 me = #c :me bob alice")))
        return state
    }

    @Test func awayNotifyMarksAndClears() {
        var state = joined()
        state.apply(.message(try! IRCMessage(parsing: ":bob!b@h AWAY :lunch")))
        #expect(state.buffer(id: "#c")?.members["bob"]?.isAway == true)
        state.apply(.message(try! IRCMessage(parsing: ":bob!b@h AWAY")))
        #expect(state.buffer(id: "#c")?.members["bob"]?.isAway == false)
    }

    @Test func silentWhoUpdatesWithoutFillingTheServerWindow() {
        var state = joined()
        let total = { state.buffers.reduce(0) { $0 + $1.lines.count } }
        let before = total()
        state.expectSilentWho("#c")
        state.apply(.message(try! IRCMessage(parsing: ":s 352 me #c a h s alice G :0 Alice")))
        state.apply(.message(try! IRCMessage(parsing: ":s 352 me #c b h s bob H :0 Bob")))
        state.apply(.message(try! IRCMessage(parsing: ":s 315 me #c :End of /WHO list.")))
        #expect(state.buffer(id: "#c")?.members["alice"]?.isAway == true)
        #expect(state.buffer(id: "#c")?.members["bob"]?.isAway == false)
        #expect(total() == before)
        // A WHO you typed yourself is still shown.
        state.apply(.message(try! IRCMessage(parsing: ":s 352 me #c b h s bob H :0 Bob")))
        #expect(total() > before)
    }
}
