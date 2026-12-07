import Foundation
import IRCKit
import Testing
@testable import SessionKit

@Suite("Channel modes")
struct ChannelModeTests {
    private func joined() -> NetworkState {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h JOIN #c")))
        return state
    }

    @Test func modeReplyAndChangesAreTracked() {
        var state = joined()
        state.apply(.message(try! IRCMessage(parsing: ":s 324 me #c +ntkl secret 25")))
        var modes = state.buffer(id: "#c")?.modes
        #expect(modes?.flags == ["n", "t"])
        #expect(modes?.key == "secret")
        #expect(modes?.limit == 25)
        #expect(modes?.summary == "+ntkl")

        state.apply(.message(try! IRCMessage(parsing: ":op!o@h MODE #c +s-t-k+b secret bad!*@*")))
        state.apply(.message(try! IRCMessage(parsing: ":op!o@h MODE #c -l")))
        modes = state.buffer(id: "#c")?.modes
        #expect(modes?.flags == ["n", "s"])
        #expect(modes?.key == nil)
        #expect(modes?.limit == nil)
        // Ban masks and member prefixes aren't flags.
        state.apply(.message(try! IRCMessage(parsing: ":op!o@h MODE #c +ov me me")))
        #expect(state.buffer(id: "#c")?.modes.flags == ["n", "s"])
    }

    @Test func leavingForgetsModes() {
        var state = joined()
        state.apply(.message(try! IRCMessage(parsing: ":s 324 me #c +nt")))
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h PART #c")))
        #expect(state.buffer(id: "#c")?.modes == ChannelModes())
    }

    @Test func dialogChangesBecomeOneModeMessage() {
        let current = ChannelModes(flags: ["n", "t"], key: "old", limit: nil)
        let desired = ChannelModes(flags: ["n", "s"], key: "new", limit: 10)
        let message = current.change(to: desired, channel: "#c")
        #expect(message?.serialized == "MODE #c +skl-tk new 10 old")
        #expect(current.change(to: current, channel: "#c") == nil)
        let removeAll = current.change(to: ChannelModes(), channel: "#c")
        #expect(removeAll?.serialized == "MODE #c -ntk old")
    }
}
