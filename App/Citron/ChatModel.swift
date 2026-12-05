import AppKit
import Foundation
import Observation
import IRCKit
import SessionKit

/// App state for one network: settings, the live session and everything shown
/// in the window. Single network for now; multiple networks come later.
@MainActor
@Observable
final class ChatModel {
    var settings: ServerSettings {
        didSet { settings.save() }
    }
    private(set) var state: NetworkState
    var selectedBufferID: String? = NetworkState.serverBufferID {
        didSet { state.activeBufferID = selectedBufferID }
    }
    private(set) var status = "Not connected"
    private(set) var isRunning = false

    @ObservationIgnored private var session: IRCSession?
    @ObservationIgnored private var connectedHost: String?
    @ObservationIgnored private var pendingFocus: String?
    @ObservationIgnored private let pathWatcher = NetworkPathWatcher()
    @ObservationIgnored private var networkAvailable: Bool?
    @ObservationIgnored private var wakeObserver: NSObjectProtocol?

    init() {
        let settings = ServerSettings.load()
        self.settings = settings
        var state = NetworkState(networkName: settings.displayName, nickname: settings.nickname)
        state.activeBufferID = NetworkState.serverBufferID
        self.state = state
        watchSystem()
    }

    var selectedBuffer: ChatBuffer? { state.buffer(id: selectedBufferID) }

    // MARK: - Connecting

    func connect() {
        guard session == nil, settings.isComplete else { return }
        let config = settings.makeConfig()
        if connectedHost != config.host {
            var fresh = NetworkState(networkName: settings.displayName, nickname: config.nickname)
            fresh.activeBufferID = NetworkState.serverBufferID
            state = fresh
            selectedBufferID = NetworkState.serverBufferID
            connectedHost = config.host
        }
        let session = IRCSession(config: config)
        self.session = session
        isRunning = true

        Task {
            for await event in session.events {
                handle(event, from: session)
            }
            if self.session === session {
                sessionEnded()
            }
        }
        Task { await session.start() }
    }

    func disconnect(reason: String? = nil) {
        guard let session else { return }
        status = "Disconnecting…"
        Task { await session.stop(quitMessage: reason ?? "Citron — https://github.com/ridzria/citron-irc") }
    }

    // MARK: - Input

    func submit(_ input: String) {
        let buffer = selectedBuffer
        let target = buffer?.kind == .server ? nil : buffer?.name
        guard let command = InputParser.parse(input, target: target, isChannel: buffer?.kind == .channel) else { return }

        switch command {
        case .send(let messages):
            guard let session, isRunning else {
                state.appendNote("Not connected. Click Connect first.", isError: true, bufferID: selectedBufferID)
                return
            }
            for message in messages {
                if message.command == "JOIN", let channels = message.params.first {
                    pendingFocus = channels.split(separator: ",").first.map(String.init)
                } else if message.command == "PRIVMSG", let to = message.params.first,
                          IRCCase.fold(to) != selectedBufferID {
                    pendingFocus = to
                }
            }
            Task {
                for message in messages {
                    await session.send(message)
                }
            }
        case .openQuery(let nick):
            selectedBufferID = state.openQuery(nick)
        case .disconnect(let reason):
            disconnect(reason: reason)
        case .error(let text):
            state.appendNote(text, isError: true, bufferID: selectedBufferID)
        }
    }

    // MARK: - Events

    private func handle(_ event: SessionEvent, from session: IRCSession) {
        state.apply(event)

        switch event {
        case .connecting(let attempt):
            status = attempt > 1 ? "Reconnecting…" : "Connecting…"
        case .connected:
            status = "Connected, signing in…"
        case .registered(let nickname):
            status = "Online as \(nickname)"
            rejoinChannels(using: session)
        case .nicknameChanged(let nickname):
            status = "Online as \(nickname)"
        case .disconnected(_, let retryIn):
            status = retryIn.map { "Offline, retrying in \($0.components.seconds)s" } ?? "Not connected"
        case .fatal(let reason):
            status = reason
        default:
            break
        }

        if let focus = pendingFocus, state.buffer(id: IRCCase.fold(focus)) != nil {
            selectedBufferID = IRCCase.fold(focus)
            pendingFocus = nil
        }
    }

    /// After a reconnect, join the channels the user was in (autojoin ones are
    /// already handled by the session).
    private func rejoinChannels(using session: IRCSession) {
        let autojoin = Set(session.config.autojoin.map(IRCCase.fold))
        let channels = state.channelsToRejoin.filter { !autojoin.contains(IRCCase.fold($0)) }
        guard !channels.isEmpty else { return }
        Task { await session.send(IRCMessage(command: "JOIN", params: [channels.joined(separator: ",")])) }
    }

    private func sessionEnded() {
        session = nil
        isRunning = false
        status = "Not connected"
    }

    // MARK: - Network and sleep

    private func watchSystem() {
        let watcher = pathWatcher
        Task {
            for await available in watcher.availability {
                networkAvailabilityChanged(available)
            }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.checkConnectionSoon()
            }
        }
    }

    private func networkAvailabilityChanged(_ available: Bool) {
        let cameBack = available && networkAvailable == false
        networkAvailable = available
        if cameBack {
            checkConnectionSoon()
        }
    }

    /// Wi-Fi back or Mac awake: reconnect now if waiting, or verify the link.
    private func checkConnectionSoon() {
        guard let session else { return }
        Task { await session.networkMayHaveChanged() }
    }
}
