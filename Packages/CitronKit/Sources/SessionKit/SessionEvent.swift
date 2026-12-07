import IRCKit

/// What a session reports to the app, in order.
public enum SessionEvent: Sendable, Equatable {
    case connecting(attempt: Int)
    case connected
    case registered(nickname: String)
    case nicknameChanged(String)
    case capabilitiesChanged(Set<String>)
    case saslSucceeded(account: String?)
    case saslFailed(reason: String)
    /// Channels can be joined now: right after registering, or — when
    /// identifying with NickServ — once NickServ confirms (or after a short wait).
    case readyToJoin
    /// Every line received from the server, parsed.
    case message(IRCMessage)
    /// A message the app sent through `IRCSession.send(_:)`.
    case sent(IRCMessage)
    /// `retryIn` is nil when the session has stopped for good.
    case disconnected(reason: String?, retryIn: Duration?)
    /// An error that stops the session (no reconnect), e.g. required SASL failed.
    case fatal(reason: String)
}
