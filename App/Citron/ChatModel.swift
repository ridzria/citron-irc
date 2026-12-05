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
    /// Small text prompts opened from the menus (LimeChat style).
    enum Prompt: String, Identifiable {
        case nickname, join, topic
        var id: String { rawValue }
    }

    var settings: ServerSettings {
        didSet { settings.save() }
    }
    private(set) var state: NetworkState
    var selectedBufferID: String? = NetworkState.serverBufferID {
        didSet { state.activeBufferID = selectedBufferID }
    }
    private(set) var status = "Not connected"
    private(set) var isRunning = false
    /// True while waiting to reconnect (enables "Cancel Reconnecting").
    private(set) var isReconnecting = false

    // Window state, shared with the menu bar.
    var isShowingSettings = false
    var isShowingMembers = true
    var prompt: Prompt?

    @ObservationIgnored private var session: IRCSession?
    @ObservationIgnored private var connectedHost: String?
    @ObservationIgnored private var pendingFocus: String?
    @ObservationIgnored private var restartAfterStop = false
    @ObservationIgnored private var history = InputHistory()
    @ObservationIgnored private var completer = NickCompleter()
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

    var isInChannel: Bool {
        selectedBuffer?.kind == .channel && selectedBuffer?.isJoined == true
    }

    // MARK: - Connecting

    func connect() {
        guard session == nil, settings.isComplete else {
            if !settings.isComplete { isShowingSettings = true }
            return
        }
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

    /// Disconnects, or cancels a pending reconnect.
    func disconnect(reason: String? = nil) {
        guard let session else { return }
        status = "Disconnecting…"
        Task { await session.stop(quitMessage: reason ?? "Citron — https://github.com/ridzria/citron-irc") }
    }

    /// Saves settings from the settings sheet. If connected and something
    /// changed, reconnects so the new settings take effect.
    func applySettings(_ newSettings: ServerSettings, connectNow: Bool) {
        let changed = newSettings != settings
        settings = newSettings
        isShowingSettings = false
        guard connectNow else { return }
        if isRunning {
            if changed {
                restartAfterStop = true
                disconnect(reason: "Reconnecting")
            }
        } else {
            connect()
        }
    }

    // MARK: - Input

    /// Text typed in the input box: remembered for ↑/↓, then run.
    func submit(_ input: String) {
        history.add(input)
        completer.reset()
        execute(input)
    }

    /// Runs a line as if typed, without adding it to the input history.
    private func execute(_ input: String) {
        let buffer = selectedBuffer
        let target = buffer?.kind == .server ? nil : buffer?.name
        guard let command = InputParser.parse(input, target: target, isChannel: buffer?.kind == .channel) else { return }

        switch command {
        case .send(let messages):
            send(messages)
        case .openQuery(let nick, let messages):
            selectedBufferID = state.openQuery(nick)
            send(messages)
        case .disconnect(let reason):
            disconnect(reason: reason)
        case .clear:
            state.clear(bufferID: selectedBufferID)
        case .close:
            closeSelectedBuffer()
        case .help:
            for line in InputParser.helpLines {
                state.appendNote(line, bufferID: selectedBufferID)
            }
        case .error(let text):
            state.appendNote(text, isError: true, bufferID: selectedBufferID)
        }
    }

    /// ↑ in the input box.
    func historyPrevious(current: String) -> String? {
        history.previous(current: current)
    }

    /// ↓ in the input box.
    func historyNext() -> String? {
        history.next()
    }

    /// Tab in the input box: complete a nickname or channel name.
    func complete(_ text: String) -> String? {
        let members = state.sortedMembers(in: selectedBufferID).map(\.nick)
        let channels = state.buffers.filter { $0.kind == .channel }.map(\.name)
        let queryNick = selectedBuffer?.kind == .query ? [selectedBuffer?.name ?? ""] : []
        return completer.complete(text, candidates: members + channels + queryNick)
    }

    /// Typing anything other than Tab starts a fresh completion.
    func inputChanged() {
        completer.reset()
    }

    // MARK: - Menu actions

    func changeNickname(to nickname: String) {
        let nick = nickname.trimmingCharacters(in: .whitespaces)
        guard !nick.isEmpty else { return }
        if isRunning {
            send([IRCMessage(command: "NICK", params: [nick])])
        }
        settings.nickname = nick
    }

    func join(_ channels: String) {
        execute("/join \(channels)")
    }

    func setTopic(_ topic: String) {
        guard isInChannel else { return }
        execute("/topic \(topic)")
    }

    func leaveSelectedChannel() {
        guard isInChannel else { return }
        execute("/part")
    }

    func requestChannelList() {
        execute("/list")
        selectedBufferID = NetworkState.serverBufferID
    }

    func clearSelectedBuffer() {
        state.clear(bufferID: selectedBufferID)
    }

    func closeSelectedBuffer() {
        guard let buffer = selectedBuffer, buffer.kind != .server else { return }
        if buffer.kind == .channel, buffer.isJoined {
            send([IRCMessage(command: "PART", params: [buffer.name])])
        }
        state.removeBuffer(id: buffer.id)
        selectedBufferID = NetworkState.serverBufferID
    }

    // MARK: - Private

    private func send(_ messages: [IRCMessage]) {
        guard !messages.isEmpty else { return }
        guard let session, isRunning, !isReconnecting else {
            state.appendNote("Not connected. Use Server → Connect first.", isError: true, bufferID: selectedBufferID)
            return
        }
        for message in messages where message.command == "JOIN" {
            pendingFocus = message.params.first?.split(separator: ",").first.map(String.init)
        }
        Task {
            for message in messages {
                await session.send(message)
            }
        }
    }

    private func handle(_ event: SessionEvent, from session: IRCSession) {
        state.apply(event)

        switch event {
        case .connecting(let attempt):
            status = attempt > 1 ? "Reconnecting…" : "Connecting…"
            isReconnecting = false
        case .connected:
            status = "Connected, signing in…"
        case .registered(let nickname):
            status = "Online as \(nickname)"
            rejoinChannels(using: session)
        case .nicknameChanged(let nickname):
            status = "Online as \(nickname)"
        case .disconnected(_, let retryIn):
            isReconnecting = retryIn != nil
            status = retryIn.map { "Offline, retrying in \($0.components.seconds)s" } ?? "Not connected"
        case .fatal(let reason):
            status = reason
        case .message(let message):
            focusOnOwnJoin(message)
        default:
            break
        }

        if let focus = pendingFocus, state.buffer(id: IRCCase.fold(focus)) != nil {
            selectedBufferID = IRCCase.fold(focus)
            pendingFocus = nil
        }
    }

    /// When we join a channel (autojoin, rejoin or a command) while looking at
    /// the server window, switch to the channel.
    private func focusOnOwnJoin(_ message: IRCMessage) {
        guard message.command == "JOIN",
              let channel = message.params.first,
              let nick = message.source?.nick,
              IRCCase.fold(nick) == IRCCase.fold(state.nickname),
              selectedBufferID == NetworkState.serverBufferID else { return }
        selectedBufferID = IRCCase.fold(channel)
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
        isReconnecting = false
        status = "Not connected"
        if restartAfterStop {
            restartAfterStop = false
            connect()
        }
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
