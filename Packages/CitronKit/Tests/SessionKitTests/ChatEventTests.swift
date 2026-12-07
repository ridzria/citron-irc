import Foundation
import IRCKit
import Testing
@testable import SessionKit

@Suite("Events for notifications and sounds")
struct ChatEventTests {
    private func joined() -> NetworkState {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h JOIN #c")))
        _ = state.drainEvents()
        return state
    }

    private func kinds(_ state: inout NetworkState, _ lines: [String]) -> [ChatEvent.Kind] {
        for line in lines { state.apply(.message(try! IRCMessage(parsing: line))) }
        return state.drainEvents().map(\.kind)
    }

    @Test func channelMessagesAndMentions() {
        var state = joined()
        #expect(kinds(&state, [
            ":a!a@h PRIVMSG #c :hello all",
            ":a!a@h PRIVMSG #c :hi me",
            ":a!a@h NOTICE #c :maintenance soon",
        ]) == [.channelMessage, .highlight, .channelNotice])
    }

    @Test func privateMessagesKnowWhenTheyStartAConversation() {
        var state = joined()
        #expect(kinds(&state, [
            ":bob!b@h PRIVMSG me :first",
            ":bob!b@h PRIVMSG me :second",
            ":NickServ!s@services NOTICE me :Password accepted",
        ]) == [.newPrivateMessage, .privateMessage, .privateNotice])
    }

    @Test func kickedAndInvited() {
        var state = joined()
        let events = { () -> [ChatEvent] in
            state.apply(.message(try! IRCMessage(parsing: ":op!o@h KICK #c me :bye")))
            state.apply(.message(try! IRCMessage(parsing: ":friend!f@h INVITE me #party")))
            return state.drainEvents()
        }()
        #expect(events.map(\.kind) == [.kicked, .invited])
        #expect(events[0].bufferName == "#c" && events[0].nick == "op" && events[0].text == "bye")
        #expect(events[1].bufferName == "#party" && events[1].nick == "friend")
    }

    @Test func ownMessagesAndServerNoticesAreNotEvents() {
        var state = joined()
        #expect(kinds(&state, [
            ":me!m@h PRIVMSG #c :my own words",
            ":irc.example.net NOTICE * :*** Looking up your hostname",
        ]).isEmpty)
    }
}
