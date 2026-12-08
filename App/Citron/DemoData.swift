import Foundation
import IRCKit
import SessionKit

/// Demo mode (`-CitronDemo` launch argument, the "Citron (Demo)" scheme):
/// made-up servers, channels, people and conversations for screenshots.
/// Nothing connects, nothing is saved, the Keychain and logs aren't touched.
enum DemoData {
    static var isActive: Bool {
        ProcessInfo.processInfo.arguments.contains("-CitronDemo")
    }

    /// The demo's "me".
    static let nickname = "citronfan"

    struct Server {
        let settings: ServerSettings
        let state: NetworkState
        /// Lines for the Mentions window, with the same times as in the chat.
        var mentions: [DemoMention] = []
    }

    struct DemoMention {
        let bufferID: String
        let nick: String
        let text: String
        let date: Date
        let isPrivate: Bool
    }

    static func servers() -> [Server] {
        [libera(), rizon()]
    }

    // MARK: - Libera.Chat

    private static func libera() -> Server {
        var settings = ServerSettings.libera
        settings.id = UUID()
        settings.nickname = nickname
        settings.channels = "#citron #swift #macos"
        var state = NetworkState(networkName: "Libera.Chat", nickname: nickname)
        var clock = Clock(minutesAgo: 95)

        state.apply(.registered(nickname: nickname), at: clock.next())
        join(&state, "#citron", clock: &clock,
             topic: "Citron — the native IRC client for macOS \u{3}03★\u{3} | Help: https://ridzria.github.io/citron-irc/ | Be kind",
             members: "@citronfan @maria +lena jonas priya kenji theo sam_ nadia",
             away: ["jonas", "theo"])
        say(&state, "#citron", "maria", "Morning everyone ☀️", clock: &clock)
        say(&state, "#citron", "lena", "Has anyone tried the new LimeChat import? It brought over all my channels and passwords", clock: &clock)
        say(&state, "#citron", nickname, "Yes — it even switched Rizon to TLS for me", clock: &clock)
        say(&state, "#citron", "kenji", "\u{2}Tip:\u{2} ⇧⌘M opens the Mentions window across all servers", clock: &clock)
        action(&state, "#citron", "priya", "waves from Lisbon", clock: &clock)
        say(&state, "#citron", "jonas", "The \u{3}04colour\u{3} \u{3}07palette\u{3} \u{3}03on\u{3} \u{3}10Ctrl+K\u{3} is so much nicer than typing numbers", clock: &clock)
        let nadiaText = "citronfan: could you share your theme file? The Solarized one looks great"
        let nadiaDate = say(&state, "#citron", "nadia", nadiaText, clock: &clock)
        say(&state, "#citron", nickname, "Sure — Settings → Appearance → Export… and I'll post it in #macos", clock: &clock)
        say(&state, "#citron", "sam_", "Mark Scrollback (⌘L) is my favourite LimeChat feature, glad it's here", clock: &clock)
        say(&state, "#citron", "theo", "brb, coffee", clock: &clock)
        say(&state, "#citron", "lena", "Does it remember my channels after a restart?", clock: &clock)
        say(&state, "#citron", "kenji", "Yes, and it shows the last messages from your logs too. ⇧⌘F searches all of them", clock: &clock)
        action(&state, "#citron", "nadia", "switches to the Lime Night theme", clock: &clock)
        say(&state, "#citron", "priya", "Love that the Dock badge only counts things meant for me", clock: &clock)
        say(&state, "#citron", "maria", "Same. And the Paste dialog saved me from flooding #swift yesterday 😅", clock: &clock)
        say(&state, "#citron", nickname, "Haha, it sends one line every half second — very polite", clock: &clock)
        say(&state, "#citron", "sam_", "Anyone know if there's a way to get notified when a friend comes online?", clock: &clock)
        say(&state, "#citron", "lena", "Not yet — it's on the Coming soon list in Help (⌘?)", clock: &clock)
        say(&state, "#citron", "kenji", "\u{1D}Highlight words\u{1D} in Settings → Notifications cover most of it for me", clock: &clock)
        say(&state, "#citron", "priya", "Okay, time for lunch. Later all! 👋", clock: &clock)

        join(&state, "#swift", clock: &clock,
             topic: "Swift programming language | Ask your question, don't ask to ask | https://swift.org",
             members: "@swiftbot +kenji citronfan dana omar felix ruby", away: ["ruby"])
        say(&state, "#swift", "dana", "Is `sending` the right keyword for passing a value into a Task?", clock: &clock)
        say(&state, "#swift", "kenji", "Yes, region-based isolation will check it for you in Swift 6", clock: &clock)
        say(&state, "#swift", "omar", "and @MainActor on the coordinator fixed my warnings", clock: &clock)

        join(&state, "#macos", clock: &clock,
             topic: "macOS chat | Tahoe tips welcome",
             members: "@mod citronfan alex bea chris", away: [])
        say(&state, "#macos", "bea", "Liquid Glass sidebar finally looks right in native apps", clock: &clock)

        // A private conversation.
        let mariaText = "Hey! Are you coming to the meetup on Friday?"
        let mariaDate = privateMessage(&state, from: "maria", mariaText, clock: &clock)
        privateMessage(&state, from: nickname, to: "maria", "Wouldn't miss it — see you there 🍋", clock: &clock)
        return Server(settings: settings, state: state, mentions: [
            DemoMention(bufferID: "#citron", nick: "nadia", text: nadiaText, date: nadiaDate, isPrivate: false),
            DemoMention(bufferID: "maria", nick: "maria", text: mariaText, date: mariaDate, isPrivate: true),
        ])
    }

    // MARK: - Rizon

    private static func rizon() -> Server {
        var settings = ServerSettings.rizon
        settings.id = UUID()
        settings.nickname = nickname
        settings.channels = "#lounge"
        var state = NetworkState(networkName: "Rizon", nickname: nickname)
        var clock = Clock(minutesAgo: 40)
        state.apply(.registered(nickname: nickname), at: clock.next())
        join(&state, "#lounge", clock: &clock,
             topic: "\u{2}Welcome to the lounge\u{2} — music, games and good company",
             members: "@host +dj_kai citronfan mika zoe", away: [])
        say(&state, "#lounge", "dj_kai", "Now playing: something mellow for a Sunday", clock: &clock)
        say(&state, "#lounge", "zoe", "perfect choice", clock: &clock)
        return Server(settings: settings, state: state)
    }

    // MARK: - Building blocks

    /// Message times spread over the last hour or two.
    private struct Clock {
        var date: Date
        init(minutesAgo: Double) { date = Date().addingTimeInterval(-minutesAgo * 60) }
        mutating func next() -> Date {
            date = date.addingTimeInterval(Double.random(in: 40...240))
            return min(date, Date())
        }
    }

    private static func apply(_ state: inout NetworkState, _ line: String, at date: Date) {
        if let message = try? IRCMessage(parsing: line) {
            state.apply(.message(message), at: date)
        }
    }

    private static func join(
        _ state: inout NetworkState, _ channel: String, clock: inout Clock,
        topic: String, members: String, away: [String]
    ) {
        let date = clock.next()
        apply(&state, ":\(nickname)!u@citron.demo JOIN \(channel)", at: date)
        apply(&state, ":demo.server 332 \(nickname) \(channel) :\(topic)", at: date)
        apply(&state, ":demo.server 353 \(nickname) = \(channel) :\(members)", at: date)
        apply(&state, ":demo.server 366 \(nickname) \(channel) :End of /NAMES list.", at: date)
        apply(&state, ":demo.server 324 \(nickname) \(channel) +nt", at: date)
        for nick in away {
            apply(&state, ":\(nick)!u@h AWAY :away", at: date)
        }
    }

    @discardableResult
    private static func say(_ state: inout NetworkState, _ channel: String, _ nick: String, _ text: String, clock: inout Clock) -> Date {
        let date = clock.next()
        apply(&state, ":\(nick)!u@citron.demo PRIVMSG \(channel) :\(text)", at: date)
        return date
    }

    private static func action(_ state: inout NetworkState, _ channel: String, _ nick: String, _ text: String, clock: inout Clock) {
        apply(&state, ":\(nick)!u@citron.demo PRIVMSG \(channel) :\u{1}ACTION \(text)\u{1}", at: clock.next())
    }

    @discardableResult
    private static func privateMessage(_ state: inout NetworkState, from nick: String, to target: String? = nil, _ text: String, clock: inout Clock) -> Date {
        let date = clock.next()
        apply(&state, ":\(nick)!u@citron.demo PRIVMSG \(target ?? nickname) :\(text)", at: date)
        return date
    }
}
