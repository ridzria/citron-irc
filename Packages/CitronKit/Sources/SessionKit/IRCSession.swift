import Foundation
import IRCKit

/// A live connection to one IRC network: connects, registers, answers PINGs
/// and reconnects with exponential backoff until `stop()` is called.
///
/// Read `events` from one consumer. A session is single-use: after `stop()`
/// (or a fatal error) its event stream ends; create a new session to reconnect.
public actor IRCSession {
    public nonisolated let config: IRCServerConfig
    public nonisolated let events: AsyncStream<SessionEvent>

    private let continuation: AsyncStream<SessionEvent>.Continuation
    private let connection = IRCConnection()
    private var core: SessionCore
    private var runTask: Task<Void, Never>?
    private var wantsConnection = false

    public init(config: IRCServerConfig) {
        self.config = config
        self.core = SessionCore(config: config)
        let (stream, continuation) = AsyncStream.makeStream(of: SessionEvent.self)
        self.events = stream
        self.continuation = continuation
    }

    public var nickname: String { core.nickname }
    public var isRegistered: Bool { core.phase == .registered }
    public var enabledCapabilities: Set<String> { core.enabledCapabilities }

    /// Starts connecting. Does nothing if already started.
    public func start() {
        guard runTask == nil else { return }
        wantsConnection = true
        runTask = Task { await self.run() }
    }

    /// Sends QUIT (if registered), closes the socket and ends the event stream.
    public func stop(quitMessage: String? = nil) async {
        wantsConnection = false
        if core.phase == .registered {
            await connection.send(IRCMessage(command: "QUIT", params: quitMessage.map { [$0] } ?? []))
        }
        await connection.disconnect()
        runTask?.cancel()
        await runTask?.value
    }

    /// Sends a message and reports it as `.sent`.
    public func send(_ message: IRCMessage) async {
        await connection.send(message)
        continuation.yield(.sent(message))
    }

    /// Delay before reconnect attempt `attempt` (1-based): 2, 4, 8 … seconds, capped at 5 minutes.
    static func reconnectDelay(forAttempt attempt: Int) -> Duration {
        let exponent = min(max(attempt, 1), 9)
        return .seconds(min(300, 1 << exponent))
    }

    // MARK: - Private

    private func run() async {
        var attempt = 0
        var lastReason: String?
        while wantsConnection, !Task.isCancelled {
            attempt += 1
            continuation.yield(.connecting(attempt: attempt))
            let stream = await connection.connect(host: config.host, port: config.port, useTLS: config.useTLS)

            for await event in stream {
                switch event {
                case .connected:
                    continuation.yield(.connected)
                    core = SessionCore(config: config)
                    let output = core.start()
                    for message in output.send {
                        await connection.send(message)
                    }

                case .line(let line):
                    guard let message = try? IRCMessage(parsing: line) else { continue }
                    continuation.yield(.message(message))
                    let output = core.handle(message)
                    for sessionEvent in output.events {
                        continuation.yield(sessionEvent)
                        if case .registered = sessionEvent { attempt = 0 }
                        if case .fatal = sessionEvent { wantsConnection = false }
                    }
                    for reply in output.send {
                        await connection.send(reply)
                    }
                    if !wantsConnection {
                        await connection.disconnect()
                    }

                case .disconnected(let reason):
                    lastReason = reason
                }
            }

            guard wantsConnection, !Task.isCancelled else { break }
            let delay = Self.reconnectDelay(forAttempt: max(attempt, 1))
            continuation.yield(.disconnected(reason: lastReason, retryIn: delay))
            do {
                try await Task.sleep(for: delay)
            } catch {
                break
            }
        }
        continuation.yield(.disconnected(reason: lastReason, retryIn: nil))
        continuation.finish()
    }
}
