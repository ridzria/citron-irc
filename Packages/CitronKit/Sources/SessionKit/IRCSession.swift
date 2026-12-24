import Foundation
import IRCKit

/// A live connection to one IRC network: connects, registers, answers PINGs,
/// detects dead connections and reconnects with exponential backoff until
/// `stop()` is called.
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
    private var backoffTask: Task<Void, Never>?
    private var watchdogTask: Task<Void, Never>?
    private var identifyTimeoutTask: Task<Void, Never>?
    private var wantsConnection = false
    private var isConnected = false
    private var lastActivity = ContinuousClock.now
    private var pingDeadline: ContinuousClock.Instant?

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
            // Wait until QUIT is on its way; otherwise the server may see the
            // socket close first and show "Remote host closed the connection"
            // instead of the quit message.
            await connection.sendFinal(IRCMessage(command: "QUIT", params: quitMessage.map { [$0] } ?? []))
            try? await Task.sleep(for: .milliseconds(300))
        }
        backoffTask?.cancel()
        watchdogTask?.cancel()
        identifyTimeoutTask?.cancel()
        await connection.disconnect()
        runTask?.cancel()
        await runTask?.value
    }

    /// Sends a message and reports it as `.sent`.
    public func send(_ message: IRCMessage) async {
        await connection.send(message)
        continuation.yield(.sent(message))
    }

    /// Call when the network comes back or the Mac wakes from sleep.
    /// Waiting to reconnect → reconnect now. Connected → check the link with a
    /// PING and drop it if the server doesn't answer within 20 seconds.
    public func networkMayHaveChanged() async {
        if let backoffTask {
            backoffTask.cancel()
        } else if isConnected, core.phase == .registered, pingDeadline == nil {
            // Only once signed in: before that, servers answer PING with
            // "You have not registered", and signing in shows the link works.
            await connection.send(IRCMessage(command: "PING", params: ["citron"]))
            pingDeadline = ContinuousClock.now + Self.wakePingTimeout
        }
    }

    // MARK: - Timing rules

    /// Delay before reconnect attempt `attempt` (1-based): 2, 4, 8 … seconds, capped at 5 minutes.
    static func reconnectDelay(forAttempt attempt: Int) -> Duration {
        let exponent = min(max(attempt, 1), 9)
        return .seconds(min(300, 1 << exponent))
    }

    /// Silence before Citron sends its own PING.
    static let idleBeforePing: Duration = .seconds(90)
    /// How long to wait for any reply after that PING.
    static let pingTimeout: Duration = .seconds(60)
    /// Shorter wait used after wake / network change.
    static let wakePingTimeout: Duration = .seconds(20)

    enum WatchdogAction: Equatable {
        case none
        case sendPing
        case timeOut
    }

    static func watchdogAction(
        now: ContinuousClock.Instant,
        lastActivity: ContinuousClock.Instant,
        pingDeadline: ContinuousClock.Instant?
    ) -> WatchdogAction {
        if let pingDeadline {
            return now >= pingDeadline ? .timeOut : .none
        }
        return now - lastActivity >= idleBeforePing ? .sendPing : .none
    }

    // MARK: - Private

    private func run() async {
        var attempt = 0
        var lastReason: String?
        while wantsConnection, !Task.isCancelled {
            attempt += 1
            continuation.yield(.connecting(attempt: attempt))
            let stream = await connection.connect(
                host: config.host,
                port: config.port,
                useTLS: config.useTLS,
                proxy: config.proxy,
                allowInvalidCertificates: config.allowInvalidCertificates,
                fallbackEncoding: String.Encoding(rawValue: config.fallbackEncoding)
            )

            for await event in stream {
                switch event {
                case .connected:
                    isConnected = true
                    markActivity()
                    startWatchdog()
                    continuation.yield(.connected)
                    identifyTimeoutTask?.cancel()
                    identifyTimeoutTask = nil
                    core = SessionCore(config: config)
                    let output = core.start()
                    for message in output.send {
                        await connection.send(message)
                    }

                case .line(let line):
                    markActivity()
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
                    if core.isWaitingForIdentify {
                        scheduleIdentifyTimeout()
                    }
                    if !wantsConnection {
                        await connection.disconnect()
                    }

                case .disconnected(let reason):
                    lastReason = reason
                }
            }
            isConnected = false
            watchdogTask?.cancel()
            watchdogTask = nil

            guard wantsConnection, !Task.isCancelled else { break }
            let delay = Self.reconnectDelay(forAttempt: max(attempt, 1))
            continuation.yield(.disconnected(reason: lastReason, retryIn: delay))
            backoffTask = Task { _ = try? await Task.sleep(for: delay) }
            await backoffTask?.value
            backoffTask = nil
        }
        continuation.yield(.disconnected(reason: lastReason, retryIn: nil))
        continuation.finish()
    }

    /// Joins channels anyway if NickServ doesn't answer within `identifyWait`.
    private func scheduleIdentifyTimeout() {
        guard identifyTimeoutTask == nil else { return }
        identifyTimeoutTask = Task {
            try? await Task.sleep(for: .seconds(SessionCore.identifyWait + 0.2))
            guard !Task.isCancelled else { return }
            await self.identifyTimedOut()
        }
    }

    private func identifyTimedOut() async {
        identifyTimeoutTask = nil
        guard isConnected else { return }
        let output = core.checkIdentifyTimeout()
        for sessionEvent in output.events {
            continuation.yield(sessionEvent)
        }
        for message in output.send {
            await connection.send(message)
        }
    }

    private func markActivity() {
        lastActivity = ContinuousClock.now
        pingDeadline = nil
    }

    private func startWatchdog() {
        watchdogTask?.cancel()
        watchdogTask = Task {
            while !Task.isCancelled {
                _ = try? await Task.sleep(for: .seconds(10))
                await self.watchdogTick()
            }
        }
    }

    private func watchdogTick() async {
        guard isConnected, !Task.isCancelled else { return }
        switch Self.watchdogAction(now: ContinuousClock.now, lastActivity: lastActivity, pingDeadline: pingDeadline) {
        case .none:
            break
        case .sendPing:
            pingDeadline = ContinuousClock.now + Self.pingTimeout
            // Not signed in yet: don't PING (servers reply "You have not
            // registered"); the deadline alone drops a silent connection.
            if core.phase == .registered {
                await connection.send(IRCMessage(command: "PING", params: ["citron"]))
            }
        case .timeOut:
            pingDeadline = nil
            await connection.disconnect(reason: "Connection timed out (the server stopped responding).")
        }
    }
}
