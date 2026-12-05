import Foundation
import Observation
import IRCKit
import SessionKit

/// Development console model: one session to Libera.Chat and a log of
/// everything that happens. Replaced by real buffers in a later batch.
@MainActor
@Observable
final class ConnectionModel {
    struct LogLine: Identifiable {
        enum Kind { case incoming, outgoing, status, error }
        let id = UUID()
        let kind: Kind
        let text: String
    }

    private(set) var lines: [LogLine] = []
    private(set) var status = "Not connected"
    private(set) var isRunning = false

    @ObservationIgnored private var session: IRCSession?
    private let maximumLines = 2_000

    func connect() {
        guard session == nil else { return }
        let nickname = "citron\(Int.random(in: 1000...9999))"
        let config = IRCServerConfig(
            host: "irc.libera.chat",
            nickname: nickname,
            username: "citron",
            realname: "Citron IRC dev build"
        )
        let session = IRCSession(config: config)
        self.session = session
        isRunning = true
        append(.status, "Connecting to \(config.host):\(config.port) (TLS) as \(nickname)…")

        Task {
            for await event in session.events {
                handle(event)
            }
            sessionEnded()
        }
        Task { await session.start() }
    }

    func disconnect() {
        guard let session else { return }
        status = "Disconnecting…"
        Task { await session.stop(quitMessage: "Citron dev build") }
    }

    /// Sends a raw IRC line, e.g. `/join #citron-test` or `PRIVMSG #citron-test :hi`.
    func sendRaw(_ text: String) {
        var raw = text.trimmingCharacters(in: .whitespaces)
        if raw.hasPrefix("/") { raw.removeFirst() }
        guard !raw.isEmpty, let session else { return }
        guard let message = try? IRCMessage(parsing: raw) else {
            append(.error, "Couldn't read that as an IRC command: \(text)")
            return
        }
        Task { await session.send(message) }
    }

    // MARK: - Private

    private func sessionEnded() {
        session = nil
        isRunning = false
        status = "Not connected"
    }

    private func handle(_ event: SessionEvent) {
        switch event {
        case .connecting(let attempt):
            status = attempt > 1 ? "Reconnecting (attempt \(attempt))…" : "Connecting…"
        case .connected:
            status = "Connected, registering…"
            append(.status, "Connected.")
        case .registered(let nickname):
            status = "Online as \(nickname)"
            append(.status, "Registered as \(nickname).")
        case .nicknameChanged(let nickname):
            status = "Online as \(nickname)"
            append(.status, "You are now known as \(nickname).")
        case .capabilitiesChanged(let capabilities):
            append(.status, "IRCv3 capabilities: \(capabilities.sorted().joined(separator: ", "))")
        case .saslSucceeded(let account):
            append(.status, "Logged in as \(account ?? "unknown account").")
        case .saslFailed(let reason):
            append(.error, "SASL failed: \(reason)")
        case .message(let message):
            append(.incoming, Self.describe(message))
        case .sent(let message):
            append(.outgoing, "→ \(message.serialized)")
        case .disconnected(let reason, let retryIn):
            let because = reason.map { ": \($0)" } ?? ""
            if let retryIn {
                let seconds = retryIn.components.seconds
                status = "Disconnected, retrying in \(seconds)s"
                append(.error, "Disconnected\(because). Retrying in \(seconds)s.")
            } else {
                append(.status, "Disconnected\(because).")
            }
        case .fatal(let reason):
            append(.error, reason)
        }
    }

    private func append(_ kind: LogLine.Kind, _ text: String) {
        lines.append(LogLine(kind: kind, text: text))
        if lines.count > maximumLines {
            lines.removeFirst(lines.count - maximumLines)
        }
    }

    private static func describe(_ message: IRCMessage) -> String {
        let nick = message.source?.nick
        switch message.command {
        case "PRIVMSG", "NOTICE":
            let target = message.params.first ?? ""
            let text = message.params.count > 1 ? message.params[message.params.count - 1] : ""
            return "\(target) <\(nick ?? "server")> \(text)"
        default:
            if message.command.count == 3, message.command.allSatisfy(\.isNumber) {
                // Numerics: first param is our own nickname, skip it.
                return message.params.dropFirst().joined(separator: " ")
            }
            return ([nick, message.command].compactMap { $0 } + message.params).joined(separator: " ")
        }
    }
}
