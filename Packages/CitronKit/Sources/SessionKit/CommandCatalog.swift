/// One `/command` as shown in the command helper and `/help`.
public struct CommandInfo: Sendable, Hashable, Identifiable {
    public let name: String
    public let aliases: [String]
    public let usage: String
    public let summary: String
    public var id: String { name }
}

/// Every command Citron understands, in the order the helper lists them
/// (most used first). Keep in step with `InputParser`.
public enum CommandCatalog {
    public static let commands: [CommandInfo] = [
        CommandInfo(name: "msg", aliases: [], usage: "/msg nick message", summary: "Send a private message"),
        CommandInfo(name: "me", aliases: ["action"], usage: "/me action", summary: "Do something (action message)"),
        CommandInfo(name: "join", aliases: ["j"], usage: "/join #channel [key]", summary: "Join a channel"),
        CommandInfo(name: "part", aliases: ["leave"], usage: "/part [#channel] [reason]", summary: "Leave a channel"),
        CommandInfo(name: "cycle", aliases: ["rejoin"], usage: "/cycle [#channel]", summary: "Leave, then rejoin a channel"),
        CommandInfo(name: "nick", aliases: [], usage: "/nick newnick", summary: "Change your nickname"),
        CommandInfo(name: "query", aliases: ["privmsg"], usage: "/query nick [message]", summary: "Start a private conversation"),
        CommandInfo(name: "notice", aliases: [], usage: "/notice nick message", summary: "Send a notice"),
        CommandInfo(name: "topic", aliases: [], usage: "/topic [#channel] [new topic]", summary: "Show or change the topic"),
        CommandInfo(name: "whois", aliases: ["wi"], usage: "/whois nick", summary: "Show information about someone"),
        CommandInfo(name: "away", aliases: [], usage: "/away [message]", summary: "Set or clear your away message"),
        CommandInfo(name: "invite", aliases: [], usage: "/invite nick [#channel]", summary: "Invite someone to a channel"),
        CommandInfo(name: "kick", aliases: ["k"], usage: "/kick [#channel] nick [reason]", summary: "Remove someone from the channel"),
        CommandInfo(name: "kickban", aliases: ["kb"], usage: "/kickban [#channel] nick [reason]", summary: "Ban and remove someone"),
        CommandInfo(name: "ban", aliases: [], usage: "/ban [#channel] nick|mask", summary: "Ban someone from the channel"),
        CommandInfo(name: "unban", aliases: [], usage: "/unban [#channel] nick|mask", summary: "Remove a ban"),
        CommandInfo(name: "op", aliases: [], usage: "/op nick [nick …]", summary: "Make someone a channel operator"),
        CommandInfo(name: "deop", aliases: [], usage: "/deop nick [nick …]", summary: "Remove operator status"),
        CommandInfo(name: "voice", aliases: [], usage: "/voice nick [nick …]", summary: "Give someone voice"),
        CommandInfo(name: "devoice", aliases: [], usage: "/devoice nick [nick …]", summary: "Remove voice"),
        CommandInfo(name: "mode", aliases: ["m"], usage: "/mode [#channel|nick] [+/-modes] [args]", summary: "Change channel or user modes"),
        CommandInfo(name: "ns", aliases: ["nickserv"], usage: "/ns command", summary: "Talk to NickServ"),
        CommandInfo(name: "cs", aliases: ["chanserv"], usage: "/cs command", summary: "Talk to ChanServ"),
        CommandInfo(name: "ctcp", aliases: [], usage: "/ctcp nick VERSION|PING|TIME", summary: "Send a CTCP request"),
        CommandInfo(name: "list", aliases: [], usage: "/list", summary: "List the channels on this server"),
        CommandInfo(name: "clear", aliases: [], usage: "/clear", summary: "Clear this window"),
        CommandInfo(name: "close", aliases: [], usage: "/close", summary: "Close this window"),
        CommandInfo(name: "ignore", aliases: [], usage: "/ignore [nick|mask]", summary: "Hide someone's messages (no name: show the list)"),
        CommandInfo(name: "unignore", aliases: [], usage: "/unignore nick|mask", summary: "Stop ignoring someone"),
        CommandInfo(name: "help", aliases: [], usage: "/help", summary: "Show all commands"),
        CommandInfo(name: "quit", aliases: ["disconnect"], usage: "/quit [message]", summary: "Disconnect from the server"),
        CommandInfo(name: "raw", aliases: ["quote"], usage: "/raw command", summary: "Send a raw IRC command"),
    ]

    /// Commands whose name (or alias) starts with `prefix`, names first,
    /// without duplicates. An empty prefix returns every command.
    public static func matches(_ prefix: String) -> [CommandInfo] {
        let typed = prefix.lowercased()
        guard !typed.isEmpty else { return commands }
        var result = commands.filter { $0.name.hasPrefix(typed) }
        for command in commands where !result.contains(command) && command.aliases.contains(where: { $0.hasPrefix(typed) }) {
            result.append(command)
        }
        return result
    }

    /// The command for an exact name or alias.
    public static func info(for name: String) -> CommandInfo? {
        let typed = name.lowercased()
        return commands.first { $0.name == typed || $0.aliases.contains(typed) }
    }
}
