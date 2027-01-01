import Foundation
import Testing
import IRCKit
@testable import SessionKit

private func incoming(_ text: String) -> SessionEvent {
    .message(try! IRCMessage(parsing: text))
}

/// A state that is registered as "me" and has joined #citron with alice (@) and bob.
private func joinedState() -> NetworkState {
    var state = NetworkState(networkName: "Test", nickname: "me")
    state.apply(.registered(nickname: "me"))
    state.apply(incoming(":me!m@host JOIN #citron"))
    state.apply(incoming(":srv 353 me = #citron :@alice bob me"))
    return state
}

@Suite("Network state: channels")
struct ChannelStateTests {
    @Test func ownJoinCreatesChannel() {
        let state = joinedState()
        let channel = state.buffer(id: "#citron")
        #expect(channel?.kind == .channel)
        #expect(channel?.isJoined == true)
        #expect(state.channelsToRejoin == ["#citron"])
        #expect(state.sortedMembers(in: "#citron").map(\.nick) == ["alice", "bob", "me"])
        #expect(state.sortedMembers(in: "#citron").first?.prefix == "@")
    }

    @Test func namesWithMultiPrefixAndUserhost() {
        var state = joinedState()
        state.apply(incoming(":srv 353 me = #citron :@+carol!c@h.example +dave!d@h"))
        let members = state.sortedMembers(in: "#citron")
        #expect(members.first { $0.nick == "carol" }?.prefix == "@+")
        #expect(members.first { $0.nick == "dave" }?.prefix == "+")
    }

    @Test func othersJoinPartQuitKick() {
        var state = joinedState()
        state.apply(incoming(":carol!c@h JOIN #citron"))
        #expect(state.buffer(id: "#citron")?.members["carol"] != nil)
        state.apply(incoming(":carol!c@h PART #citron :bye"))
        #expect(state.buffer(id: "#citron")?.members["carol"] == nil)
        #expect(state.buffer(id: "#citron")?.lines.last?.text == "carol left (bye).")
        state.apply(incoming(":bob!b@h QUIT :Ping timeout"))
        #expect(state.buffer(id: "#citron")?.members["bob"] == nil)
        #expect(state.buffer(id: "#citron")?.lines.last?.kind == .quit)
        state.apply(incoming(":alice!a@h KICK #citron me :out"))
        #expect(state.buffer(id: "#citron")?.isJoined == false)
        #expect(state.channelsToRejoin.isEmpty)
    }

    @Test func ownPartStopsRejoin() {
        var state = joinedState()
        state.apply(incoming(":me!m@h PART #citron"))
        #expect(state.buffer(id: "#citron")?.isJoined == false)
        #expect(state.channelsToRejoin.isEmpty)
    }

    @Test func nickChangeRenamesMember() {
        var state = joinedState()
        state.apply(incoming(":alice!a@h NICK :alicia"))
        let members = state.sortedMembers(in: "#citron")
        #expect(members.first?.nick == "alicia")
        #expect(members.first?.prefix == "@")
        state.apply(incoming(":me!m@h NICK :lime"))
        #expect(state.nickname == "lime")
    }

    @Test func modeChangesUpdatePrefixes() {
        var state = joinedState()
        state.apply(incoming(":alice!a@h MODE #citron +o-o+l bob alice 50"))
        #expect(state.buffer(id: "#citron")?.members["bob"]?.prefix == "@")
        #expect(state.buffer(id: "#citron")?.members["alice"]?.prefix == "")
        state.apply(incoming(":alice!a@h MODE #citron +bv *!*@spam bob"))
        #expect(state.buffer(id: "#citron")?.members["bob"]?.prefix == "@+")
    }

    @Test func isupportPrefixIsUsed() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.apply(incoming(":srv 005 me PREFIX=(qaohv)~&@%+ NETWORK=Libera.Chat :are supported by this server"))
        state.apply(incoming(":me!m@h JOIN #c"))
        state.apply(incoming(":srv 353 me = #c :%half ~owner +voice"))
        #expect(state.sortedMembers(in: "#c").map(\.nick) == ["owner", "half", "voice"])
        #expect(state.networkName == "Libera.Chat")
        #expect(state.buffers[0].name == "Libera.Chat")
    }

    @Test func topic() {
        var state = joinedState()
        state.apply(incoming(":srv 332 me #citron :Welcome to Citron"))
        #expect(state.buffer(id: "#citron")?.topic == "Welcome to Citron")
        state.apply(incoming(":alice!a@h TOPIC #citron :New topic"))
        #expect(state.buffer(id: "#citron")?.topic == "New topic")
        #expect(state.buffer(id: "#citron")?.lines.last?.text == "alice changed the topic to: New topic")
    }

    @Test func disconnectMarksChannelsButKeepsRejoin() {
        var state = joinedState()
        state.apply(.disconnected(reason: "Connection lost (network unavailable).", retryIn: .seconds(2)))
        #expect(state.buffer(id: "#citron")?.isJoined == false)
        #expect(state.buffer(id: "#citron")?.members.isEmpty == true)
        #expect(state.channelsToRejoin == ["#citron"])
        #expect(state.buffers[0].lines.last?.text == "Disconnected: Connection lost (network unavailable). Reconnecting in 2s.")
    }

    @Test func caseInsensitiveChannelNames() {
        var state = joinedState()
        state.apply(incoming(":alice!a@h PRIVMSG #CITRON :hi"))
        #expect(state.buffers.filter { $0.kind == .channel }.count == 1)
        #expect(state.buffer(id: "#citron")?.lines.last?.text == "hi")
    }
}

@Suite("Network state: messages")
struct MessageStateTests {
    @Test func channelMessageCountsUnread() {
        var state = joinedState()
        state.apply(incoming(":alice!a@h PRIVMSG #citron :hello all"))
        let line = state.buffer(id: "#citron")?.lines.last
        #expect(line?.nick == "alice")
        #expect(line?.kind == .message)
        #expect(line?.isHighlight == false)
        #expect(state.buffer(id: "#citron")?.unreadCount == 1)
    }

    @Test func mentionIsHighlight() {
        var state = joinedState()
        state.apply(incoming(":alice!a@h PRIVMSG #citron :hey ME, look"))
        #expect(state.buffer(id: "#citron")?.lines.last?.isHighlight == true)
        #expect(state.buffer(id: "#citron")?.highlightCount == 1)
        state.apply(incoming(":alice!a@h PRIVMSG #citron :meme time"))
        #expect(state.buffer(id: "#citron")?.lines.last?.isHighlight == false)
    }

    @Test func activeBufferStaysRead() {
        var state = joinedState()
        state.apply(incoming(":alice!a@h PRIVMSG #citron :one"))
        state.activeBufferID = "#citron"
        #expect(state.buffer(id: "#citron")?.unreadCount == 0)
        state.apply(incoming(":alice!a@h PRIVMSG #citron :two"))
        #expect(state.buffer(id: "#citron")?.unreadCount == 0)
    }

    @Test func privateMessageOpensQuery() {
        var state = joinedState()
        state.apply(incoming(":Zoe!z@h PRIVMSG me :psst"))
        let query = state.buffer(id: "zoe")
        #expect(query?.kind == .query)
        #expect(query?.name == "Zoe")
        #expect(query?.lines.last?.isHighlight == true)
    }

    @Test func actionIsParsed() {
        var state = joinedState()
        state.apply(incoming(":alice!a@h PRIVMSG #citron :\u{1}ACTION waves\u{1}"))
        let line = state.buffer(id: "#citron")?.lines.last
        #expect(line?.kind == .action)
        #expect(line?.text == "waves")
    }

    @Test func ctcpRequestGoesToServerWindow() {
        var state = joinedState()
        state.apply(incoming(":alice!a@h PRIVMSG me :\u{1}VERSION\u{1}"))
        #expect(state.buffer(id: "alice") == nil)
        #expect(state.buffers[0].lines.last?.text == "CTCP VERSION request from alice.")
    }

    @Test func serviceNoticeGoesToServerWindow() {
        var state = joinedState()
        state.apply(incoming(":NickServ!NickServ@services. NOTICE me :This nickname is registered."))
        #expect(state.buffer(id: "nickserv") == nil)
        #expect(state.buffers[0].lines.last?.kind == .notice)
    }

    @Test func ownEchoGoesToTargetBuffer() {
        var state = joinedState()
        state.apply(.capabilitiesChanged(["echo-message"]))
        state.apply(incoming(":me!m@h PRIVMSG #citron :my message"))
        let line = state.buffer(id: "#citron")?.lines.last
        #expect(line?.isSelf == true)
        #expect(state.buffer(id: "#citron")?.unreadCount == 0)
        state.openQuery("Zoe")
        state.apply(incoming(":me!m@h PRIVMSG Zoe :hi zoe"))
        #expect(state.buffer(id: "zoe")?.lines.last?.isSelf == true)
    }

    @Test func ownMessageWithoutQueryStaysInActiveWindow() {
        var state = joinedState()
        state.activeBufferID = "#citron"
        state.apply(incoming(":me!m@h PRIVMSG Zoe :psst"))
        #expect(state.buffer(id: "zoe") == nil)
        #expect(state.buffer(id: "#citron")?.lines.last?.text == "→ *Zoe* psst")
    }

    @Test func clearAndRemove() {
        var state = joinedState()
        state.apply(incoming(":alice!a@h PRIVMSG #citron :one"))
        state.clear(bufferID: "#citron")
        #expect(state.buffer(id: "#citron")?.lines.isEmpty == true)
        #expect(state.buffer(id: "#citron")?.unreadCount == 0)
        state.activeBufferID = "#citron"
        state.removeBuffer(id: "#citron")
        #expect(state.buffer(id: "#citron") == nil)
        #expect(state.activeBufferID == NetworkState.serverBufferID)
        state.removeBuffer(id: NetworkState.serverBufferID)
        #expect(state.buffers.count == 1)
    }

    @Test func sentIsShownOnlyWithoutEchoMessage() {
        var state = joinedState()
        let message = IRCMessage(command: "PRIVMSG", params: ["#citron", "local echo"])
        state.apply(.sent(message))
        #expect(state.buffer(id: "#citron")?.lines.last?.text == "local echo")
        let count = state.buffer(id: "#citron")?.lines.count
        state.apply(.capabilitiesChanged(["echo-message"]))
        state.apply(.sent(message))
        #expect(state.buffer(id: "#citron")?.lines.count == count)
    }

    @Test func serverTimeIsUsedForLineDate() {
        var state = joinedState()
        state.apply(incoming("@time=2026-12-02T04:40:00.000Z :alice!a@h PRIVMSG #citron :from history"))
        #expect(state.buffer(id: "#citron")?.lines.last?.date.timeIntervalSince1970 == 1_796_186_400)
    }

    @Test func errorNumericGoesToChannel() {
        var state = joinedState()
        state.apply(incoming(":srv 404 me #citron :Cannot send to channel"))
        #expect(state.buffer(id: "#citron")?.lines.last?.kind == .error)
        state.apply(incoming(":srv 401 me nobody :No such nick/channel"))
        #expect(state.buffers[0].lines.last?.kind == .error)
    }

    @Test func openQueryAndNotes() {
        var state = joinedState()
        let id = state.openQuery("Zoe")
        #expect(id == "zoe")
        state.appendNote("Usage: /msg nick message", isError: true, bufferID: id)
        #expect(state.buffer(id: "zoe")?.lines.last?.kind == .error)
        #expect(state.sortedBuffers.map(\.id) == ["*", "#citron", "zoe"])
    }

    @Test func mentions() {
        #expect(NetworkState.mentions("citron", in: "hi citron!"))
        #expect(NetworkState.mentions("citron", in: "CITRON: ping"))
        #expect(!NetworkState.mentions("citron", in: "citron_bot says hi"))
        #expect(NetworkState.mentions("[lime]", in: "hey {lime}"))
    }
}

@Suite("Network state: highlights and SASL lines")
struct HighlightStateTests {
    @Test func mentionSetsLastHighlight() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.apply(.registered(nickname: "me"))
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h JOIN #c")))
        #expect(state.lastHighlight == nil)
        state.apply(.message(try! IRCMessage(parsing: ":alice!a@h PRIVMSG #c :hey \u{02}me\u{02}!")))
        let highlight = state.lastHighlight
        #expect(highlight?.bufferID == "#c")
        #expect(highlight?.line.nick == "alice")
        #expect(highlight?.isPrivate == false)
        state.apply(.message(try! IRCMessage(parsing: ":Zoe!z@h PRIVMSG me :psst")))
        #expect(state.lastHighlight?.isPrivate == true)
        #expect(state.lastHighlight?.sequence ?? 0 > highlight?.sequence ?? 0)
    }

    @Test func ownMessagesNeverHighlight() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h JOIN #c")))
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h PRIVMSG #c :talking about me")))
        #expect(state.lastHighlight == nil)
    }

    @Test func saslNumericsAreHidden() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        let before = state.buffers[0].lines.count
        for line in [":s 904 me :SASL authentication failed", ":s 906 me :SASL authentication aborted", ":s 900 me me!m@h me :You are now logged in as me"] {
            state.apply(.message(try! IRCMessage(parsing: line)))
        }
        #expect(state.buffers[0].lines.count == before)
    }
}

@Suite("Network state: channel list")
struct ChannelListStateTests {
    private func incoming(_ text: String) -> SessionEvent {
        .message(try! IRCMessage(parsing: text))
    }

    @Test func collectsListWithoutFloodingServerWindow() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        let before = state.buffers[0].lines.count
        state.apply(incoming(":s 321 me Channel :Users  Name"))
        #expect(state.channelListProgress.isLoading)
        state.apply(incoming(":s 322 me #citron 12 :[+nt] Citron \u{02}IRC\u{02}"))
        state.apply(incoming(":s 322 me #swift 340 :Swift talk"))
        #expect(state.channelListProgress.receivedCount == 2)
        #expect(state.buffers[0].lines.count == before)
        state.apply(incoming(":s 323 me :End of /LIST"))
        #expect(!state.channelListProgress.isLoading)
        #expect(state.channelListProgress.completedCount == 1)
        #expect(state.lastChannelList == [
            ChannelListing(name: "#citron", userCount: 12, topic: "[+nt] Citron \u{02}IRC\u{02}"),
            ChannelListing(name: "#swift", userCount: 340, topic: "Swift talk"),
        ])
        #expect(state.buffers[0].lines.count == before + 1)
    }

    @Test func worksWithoutListStart() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.apply(incoming(":s 322 me #only 3 :"))
        #expect(state.channelListProgress.isLoading)
        state.apply(incoming(":s 323 me :End of /LIST"))
        #expect(state.lastChannelList.map(\.name) == ["#only"])
    }

    @Test func disconnectAbandonsDownload() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.apply(incoming(":s 321 me Channel :Users  Name"))
        state.apply(incoming(":s 322 me #a 1 :x"))
        state.apply(.disconnected(reason: nil, retryIn: .seconds(2)))
        #expect(!state.channelListProgress.isLoading)
        #expect(state.channelListProgress.completedCount == 0)
        #expect(state.lastChannelList.isEmpty)
    }
}

@Suite("Network state: member version")
struct MemberVersionTests {
    @Test func versionChangesOnlyWithMembers() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h JOIN #c")))
        state.apply(.message(try! IRCMessage(parsing: ":s 353 me = #c :@alice bob me")))
        let version = state.buffer(id: "#c")?.membersVersion ?? 0
        state.apply(.message(try! IRCMessage(parsing: ":alice!a@h PRIVMSG #c :hello")))
        #expect(state.buffer(id: "#c")?.membersVersion == version)
        state.apply(.message(try! IRCMessage(parsing: ":carol!c@h JOIN #c")))
        #expect(state.buffer(id: "#c")?.membersVersion != version)
    }
}

@Suite("Network state: logging hooks")
struct LoggingHookTests {
    @Test func drainReturnsNewLinesOnce() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h JOIN #c")))
        state.apply(.message(try! IRCMessage(parsing: ":alice!a@h PRIVMSG #c :hello")))
        let drained = state.drainAppendedLines()
        #expect(drained.map(\.line.text) == ["You joined #c.", "hello"])
        #expect(drained.last?.bufferID == "#c")
        #expect(drained.last?.bufferKind == .channel)
        #expect(state.drainAppendedLines().isEmpty)
    }

    @Test func restoreHistoryIntoFreshBuffer() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        let old = [
            ChatLine(id: 0, date: Date(timeIntervalSince1970: 1), kind: .message, nick: "alice", text: "yesterday"),
            ChatLine(id: 0, date: Date(timeIntervalSince1970: 2), kind: .action, nick: "bob", text: "waves"),
        ]
        state.restoreHistory(bufferName: "#c", isChannel: true, lines: old)
        let buffer = state.buffer(id: "#c")
        #expect(buffer?.lines.map(\.text) == [
            state.dayDividerText(for: old[0].date), "yesterday", "waves", "Above: earlier messages from your logs",
        ])
        #expect(buffer?.lines.map(\.isDivider) == [true, false, false, true])
        #expect(buffer?.isJoined == false)
        #expect(buffer?.unreadCount == 0)
        #expect(state.drainAppendedLines().isEmpty)
        // Joining afterwards appends after the history, with higher IDs.
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h JOIN #c")))
        let lines = state.buffer(id: "#c")?.lines ?? []
        #expect(lines.last?.text == "You joined #c.")
        #expect(lines.map(\.id) == lines.map(\.id).sorted())
        // A buffer that already has lines is left alone.
        state.restoreHistory(bufferName: "#c", isChannel: true, lines: old)
        #expect(state.buffer(id: "#c")?.lines.count == lines.count)
    }

    @Test func savedChannelsAreListedButNotJoined() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.addChannel("#Saved")
        state.addChannel("#saved")   // same channel, different case
        state.addChannel("alice")    // not a channel name: ignored
        let channels = state.buffers.filter { $0.kind == .channel }
        #expect(channels.map(\.name) == ["#Saved"])
        #expect(channels.first?.isJoined == false)
        #expect(state.channelsToRejoin.isEmpty)
        // Joining it later uses the same window.
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h JOIN #saved")))
        #expect(state.buffers.filter { $0.kind == .channel }.count == 1)
        #expect(state.buffer(id: "#saved")?.isJoined == true)
    }

    @Test func stopRejoiningKeepsTheWindow() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h JOIN #c")))
        #expect(state.channelsToRejoin == ["#c"])
        state.stopRejoining("#C")
        #expect(state.channelsToRejoin.isEmpty)
        #expect(state.buffer(id: "#c")?.isJoined == true)
    }

    @Test func markAllAsReadClearsCounts() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h JOIN #c")))
        state.apply(.message(try! IRCMessage(parsing: ":bob!b@h PRIVMSG #c :hi me")))
        state.apply(.message(try! IRCMessage(parsing: ":bob!b@h PRIVMSG me :private")))
        #expect(state.buffers.contains { $0.unreadCount > 0 })
        state.markAllAsRead()
        #expect(state.buffers.allSatisfy { $0.unreadCount == 0 && $0.highlightCount == 0 })
    }

    @Test func explainsSASLRequiredDisconnects() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.apply(.message(try! IRCMessage(parsing: "ERROR :Closing Link: 1.2.3.4 (SASL authentication to a NickServ account with a verified email address is required to connect from your current network.)")))
        let texts = state.buffers[0].lines.map(\.text)
        #expect(texts.contains { $0.contains("only accepts registered nicknames") })
        #expect(NetworkState.advice(forClosing: "Closing Link: (Quit: bye)") == nil)
    }

    @Test func kindRawValuesAreStable() {
        #expect(ChatLine.Kind.message.rawValue == "message")
        #expect(ChatLine.Kind(rawValue: "action") == .action)
    }
}

@Suite("Unread counts across restarts")
struct UnreadRestoreTests {
    @Test func snapshotSkipsServerWindowAndReadWindows() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.addChannel("#a")
        state.addChannel("#b")
        state.apply(.message(try! IRCMessage(parsing: ":me!u@h JOIN #a")))
        state.apply(.message(try! IRCMessage(parsing: ":bob!u@h PRIVMSG #a :hi me")))
        state.apply(.message(try! IRCMessage(parsing: ":bob!u@h PRIVMSG #a :again")))
        let snapshot = state.unreadSnapshot
        #expect(snapshot["#a"] == UnreadCounts(unread: 2, highlights: 1))
        #expect(snapshot["#b"] == nil)
        #expect(snapshot[NetworkState.serverBufferID] == nil)
    }

    @Test func restoreAppliesNowAndOnCreation() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.addChannel("#a")
        state.restoreUnread(["#a": UnreadCounts(unread: 5, highlights: 2), "#later": UnreadCounts(unread: 3, highlights: 0)])
        #expect(state.buffer(id: "#a")?.unreadCount == 5)
        #expect(state.buffer(id: "#a")?.highlightCount == 2)
        #expect(state.buffer(id: "#later") == nil)
        state.apply(.message(try! IRCMessage(parsing: ":me!u@h JOIN #later")))
        #expect(state.buffer(id: "#later")?.unreadCount == 3)
    }

    @Test func activeWindowStaysAtZero() {
        var state = NetworkState(networkName: "Test", nickname: "me")
        state.addChannel("#a")
        state.activeBufferID = "#a"
        state.restoreUnread(["#a": UnreadCounts(unread: 4, highlights: 1)])
        #expect(state.buffer(id: "#a")?.unreadCount == 0)
    }
}

@Suite("Network state: date lines")
struct DayDividerTests {
    /// A state with a fixed UTC calendar and English dates, so tests don't
    /// depend on the Mac's settings.
    private func fixedState() -> NetworkState {
        var state = NetworkState(networkName: "Test", nickname: "me")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        state.dividerCalendar = calendar
        state.dividerLocale = Locale(identifier: "en_US_POSIX")
        return state
    }

    /// 22 December 2026 at the given UTC hour and minute.
    private func dec22(_ hour: Int, _ minute: Int = 0, plusDays days: Int = 0) -> Date {
        Date(timeIntervalSince1970: 1_797_897_600 + Double(days * 86_400 + hour * 3_600 + minute * 60))
    }

    @Test func textNamesTheDay() {
        let state = fixedState()
        let text = state.dayDividerText(for: dec22(12))
        #expect(text.contains("Tuesday"))
        #expect(text.contains("December"))
        #expect(text.contains("22"))
        #expect(text.contains("2026"))
    }

    @Test func restoredLinesAcrossDays() {
        var state = fixedState()
        let old = [
            ChatLine(id: 0, date: dec22(20, 42), kind: .message, nick: "alice", text: "first"),
            ChatLine(id: 0, date: dec22(21, 13), kind: .message, nick: "alice", text: "same day"),
            ChatLine(id: 0, date: dec22(9, 0, plusDays: 5), kind: .message, nick: "bob", text: "later"),
        ]
        state.restoreHistory(bufferName: "alice", isChannel: false, lines: old)
        let lines = state.buffer(id: "alice")?.lines ?? []
        #expect(lines.map(\.text) == [
            state.dayDividerText(for: dec22(20, 42)), "first", "same day",
            state.dayDividerText(for: dec22(9, 0, plusDays: 5)), "later",
            "Above: earlier messages from your logs",
        ])
        #expect(lines.filter(\.isDivider).count == 3)
        #expect(state.buffer(id: "alice")?.unreadCount == 0)
        #expect(state.drainAppendedLines().isEmpty)
    }

    @Test func liveLinesAcrossMidnight() {
        var state = fixedState()
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h JOIN #c")), at: dec22(23, 50))
        state.apply(.message(try! IRCMessage(parsing: ":alice!a@h PRIVMSG #c :before")), at: dec22(23, 59))
        state.apply(.message(try! IRCMessage(parsing: ":alice!a@h PRIVMSG #c :after")), at: dec22(0, 1, plusDays: 1))
        let lines = state.buffer(id: "#c")?.lines ?? []
        #expect(lines.map(\.text) == ["You joined #c.", "before", state.dayDividerText(for: dec22(0, 1, plusDays: 1)), "after"])
        #expect(lines.map(\.isDivider) == [false, false, true, false])
        // Date lines are display only: never logged.
        #expect(state.drainAppendedLines().map(\.line.text) == ["You joined #c.", "before", "after"])
    }

    @Test func sameDayHasNoDivider() {
        var state = fixedState()
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h JOIN #c")), at: dec22(8))
        state.apply(.message(try! IRCMessage(parsing: ":alice!a@h PRIVMSG #c :hello")), at: dec22(22))
        #expect(state.buffer(id: "#c")?.lines.contains(where: \.isDivider) == false)
    }

    @Test func dividerIsNotUnread() {
        var state = fixedState()
        state.apply(.message(try! IRCMessage(parsing: ":me!m@h JOIN #c")), at: dec22(23))
        let before = state.buffer(id: "#c")?.unreadCount ?? 0
        state.apply(.message(try! IRCMessage(parsing: ":alice!a@h PRIVMSG #c :next day")), at: dec22(1, plusDays: 1))
        let after = state.buffer(id: "#c")?.unreadCount ?? 0
        // One message, one unread at most: the date line adds nothing.
        #expect(after - before <= 1)
    }
}
