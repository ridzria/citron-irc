import Foundation
import Observation
import IRCKit
import LogKit
import SessionKit

/// One server in the list: its settings, live session and chat state.
@MainActor
@Observable
final class ServerConnection: Identifiable {
    let id: UUID
    private(set) var settings: ServerSettings
    private(set) var state: NetworkState
    private(set) var status = "Not connected"
    private(set) var isRunning = false
    /// True while waiting to reconnect (enables "Cancel Reconnecting").
    private(set) var isReconnecting = false
    /// True once the server has signed us in (001 welcome) — ready to chat.
    private(set) var isOnline = false

    /// The searchable channel list (from the last download or the saved copy).
    private(set) var channelListRows: [ChannelListRow] = []
    private(set) var channelListDate: Date?
    /// Download progress for the Channel List window. Kept apart from `state`
    /// (and updated every 200 channels) so chat traffic doesn't redraw that window.
    private(set) var channelListProgress = ChannelListProgress()

    /// Called when settings change (to save the server list).
    @ObservationIgnored var onSettingsChange: ((ServerSettings) -> Void)?
    /// Asks the app to show a buffer. `onlyFromServerWindow`: only if the user
    /// is looking at this server's server window (used for automatic joins).
    @ObservationIgnored var onFocusRequest: ((_ bufferID: String, _ onlyFromServerWindow: Bool) -> Void)?
    /// A new mention or private message arrived.
    @ObservationIgnored var onHighlight: ((HighlightEvent) -> Void)?
    /// Something for Settings → Notifications → Events (notification / sound).
    @ObservationIgnored var onEvent: ((ChatEvent) -> Void)?

    @ObservationIgnored private var session: IRCSession?
    @ObservationIgnored private var connectedHost: String?
    @ObservationIgnored private var pendingFocus: String?
    @ObservationIgnored private var restartAfterStop = false
    @ObservationIgnored private var savedChannelListLoaded = false
    /// Where chat lines are saved (set by AppModel; nil if the log database couldn't open).
    @ObservationIgnored var logStore: LogStore?
    @ObservationIgnored private var historyRestored = false
    /// Saved unread counts are put back once per launch, not on every reconnect.
    @ObservationIgnored private var unreadRestored = false
    /// Called when saved unread counts were put back (to refresh the Dock badge).
    @ObservationIgnored var onCountsRestored: (() -> Void)?
    /// Sorted member lists per buffer, reused until the members change.
    @ObservationIgnored private var memberCache: [String: (version: Int, members: [ChatMember])] = [:]

    init(settings: ServerSettings) {
        self.id = settings.id
        self.settings = settings
        var state = NetworkState(networkName: settings.displayName, nickname: settings.nickname)
        state.activeBufferID = nil
        for channel in settings.savedChannels {
            state.addChannel(channel)
        }
        state.ignoreMasks = settings.ignores
        state.highlightWords = HighlightSettings.words
        self.state = state
    }

    /// Signed in and ready to send messages.
    var isConnected: Bool { isRunning && isOnline }

    /// Which buffer the user is looking at in this server (nil if another server).
    func setActiveBuffer(_ bufferID: String?) {
        if state.activeBufferID != bufferID {
            state.activeBufferID = bufferID
        }
    }

    // MARK: - Connecting

    /// Demo mode: shows made-up conversations; never connects or sends.
    @ObservationIgnored private var isDemo = false

    func loadDemo(_ demoState: NetworkState) {
        isDemo = true
        state = demoState
        isRunning = true
        isOnline = true
        status = "Online as \(demoState.nickname) (demo)"
    }

    func connect() {
        guard !isDemo, session == nil, settings.isComplete else { return }
        let config = settings.makeConfig(
            serverPassword: Keychain.password(for: settings.serverPasswordKey),
            nicknamePassword: Keychain.password(for: settings.nicknamePasswordKey),
            proxyPassword: settings.proxyMode == "socks5" ? Keychain.password(for: settings.proxyPasswordKey) : nil
        )
        if connectedHost != config.host {
            let active = state.activeBufferID
            state = NetworkState(networkName: settings.displayName, nickname: config.nickname)
            memberCache = [:]
            MessageLogCache.removeLogs(forServer: id)
            state.activeBufferID = active == nil ? nil : NetworkState.serverBufferID
            for channel in settings.savedChannels {
                state.addChannel(channel)
            }
            state.ignoreMasks = settings.ignores
            state.highlightWords = HighlightSettings.words
            if active != nil { onFocusRequest?(NetworkState.serverBufferID, false) }
            connectedHost = config.host
            historyRestored = false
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
        Task {
            // Show earlier messages from the logs before the first JOIN arrives.
            await restoreHistoryIfNeeded()
            restoreUnreadIfNeeded()
            await session.start()
        }
    }

    /// Disconnects, or cancels a pending reconnect.
    func disconnect(reason: String? = nil) {
        guard let session else { return }
        status = "Disconnecting…"
        let quit = settings.quitMessage.trimmingCharacters(in: .whitespaces)
        Task { await session.stop(quitMessage: reason ?? (quit.isEmpty ? Self.defaultQuitMessage : quit)) }
    }

    /// Plain text: many networks drop quit messages that contain links.
    static let defaultQuitMessage = "Citron IRC for Mac"

    /// Sends a ready-made message (e.g. from the Mode… dialog).
    func sendRaw(_ message: IRCMessage, noteIn bufferID: String?) {
        send([message], noteIn: bufferID)
    }

    /// Channel Properties → "When creating the channel": if we're the only
    /// one in the channel and an operator, it was just created — set its
    /// modes and topic.
    private func applyChannelSetup(_ channel: String, using session: IRCSession) {
        let folded = IRCCase.fold(channel)
        guard let setup = settings.channelSetup[folded], !setup.isEmpty,
              let buffer = state.buffer(id: folded), buffer.members.count == 1,
              buffer.members[IRCCase.fold(state.nickname)]?.prefix.contains("@") == true else { return }
        var messages: [IRCMessage] = []
        let modes = setup.modes.split(separator: " ").map(String.init)
        if !modes.isEmpty {
            messages.append(IRCMessage(command: "MODE", params: [channel] + modes))
        }
        let topic = setup.topic.trimmingCharacters(in: .whitespaces)
        if !topic.isEmpty {
            messages.append(IRCMessage(command: "TOPIC", params: [channel, topic]))
        }
        Task {
            for message in messages { await session.send(message) }
        }
    }

    /// Settings → Notifications → Highlight words changed.
    func setHighlightWords(_ words: [String]) {
        state.highlightWords = words
    }

    /// True if this nickname is on the ignore list (as a plain nick mask).
    func isIgnored(_ nick: String) -> Bool {
        let mask = IRCCase.fold(IgnoreMask.normalize(nick))
        return settings.ignores.contains { IRCCase.fold($0) == mask }
    }

    /// `/ignore mask` (nil: show the list).
    private func ignore(_ mask: String?, noteIn bufferID: String?) {
        guard let mask else {
            let list = settings.ignores.isEmpty ? "nobody" : settings.ignores.joined(separator: ", ")
            state.appendNote("Ignored on \(settings.displayName): \(list).", bufferID: bufferID)
            return
        }
        let normalized = IgnoreMask.normalize(mask)
        if !settings.ignores.contains(where: { IRCCase.fold($0) == IRCCase.fold(normalized) }) {
            var updated = settings
            updated.ignores.append(normalized)
            update(updated, connectNow: false)
        }
        state.appendNote("Ignoring \(normalized). Type /unignore \(mask) to undo.", bufferID: bufferID)
    }

    private func unignore(_ mask: String, noteIn bufferID: String?) {
        let normalized = IRCCase.fold(IgnoreMask.normalize(mask))
        var updated = settings
        updated.ignores.removeAll { IRCCase.fold($0) == normalized || IRCCase.fold($0) == IRCCase.fold(mask) }
        guard updated.ignores.count != settings.ignores.count else {
            state.appendNote("\(mask) wasn't on the ignore list.", isError: true, bufferID: bufferID)
            return
        }
        update(updated, connectNow: false)
        state.appendNote("No longer ignoring \(mask).", bufferID: bufferID)
    }

    /// After joining: one quiet WHO to learn who's away (skipped for very
    /// big channels; away-notify keeps it up to date afterwards).
    private func askWhoIsAway(in channel: String, using session: IRCSession) {
        guard let buffer = state.buffer(id: IRCCase.fold(channel)), buffer.members.count <= 500 else { return }
        state.expectSilentWho(channel)
        Task { await session.send(IRCMessage(command: "WHO", params: [channel])) }
    }

    /// Clicking a #channel in the messages: join it (and show it once joined).
    func joinAndShow(_ channel: String) {
        if let buffer = state.buffer(id: IRCCase.fold(channel)), buffer.isJoined {
            onFocusRequest?(buffer.id, false)
            return
        }
        pendingFocus = channel
        join(channel: channel)
    }

    /// Lists a channel in the sidebar without joining it.
    func listChannel(_ name: String) {
        state.addChannel(name)
    }

    func markAllAsRead() {
        state.markAllAsRead()
    }

    /// Joins a channel from the sidebar, with its saved key if it has one.
    func join(channel: String) {
        guard let session, let message = SessionCore.joinMessage([channel], keys: settings.channelKeys) else { return }
        Task { await session.send(message) }
    }

    /// Replaces the settings. With `connectNow`, connects — or reconnects if
    /// already connected and something changed.
    func update(_ newSettings: ServerSettings, connectNow: Bool) {
        let changed = newSettings != settings
        let oldSaved = Set(settings.savedChannels.map(IRCCase.fold))
        settings = newSettings
        state.ignoreMasks = newSettings.ignores
        syncSavedChannels(previous: oldSaved)
        // Newly unticked channels aren't rejoined when reconnecting.
        for channel in newSettings.savedChannels where !oldSaved.contains(IRCCase.fold(channel)) {
            state.stopRejoining(channel)
        }
        if changed { onSettingsChange?(newSettings) }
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

    /// Connects, or disconnects and connects again with fresh passwords.
    func reconnect() {
        if isRunning {
            restartAfterStop = true
            disconnect(reason: "Reconnecting")
        } else {
            connect()
        }
    }

    /// Members of a channel, operators first. Sorting 2,000+ members on every
    /// message made busy channels slow, so the result is cached per version.
    func sortedMembers(in bufferID: String) -> [ChatMember] {
        guard let buffer = state.buffer(id: bufferID) else { return [] }
        if let cached = memberCache[bufferID], cached.version == buffer.membersVersion {
            return cached.members
        }
        let members = state.sortedMembers(in: bufferID)
        memberCache[bufferID] = (buffer.membersVersion, members)
        return members
    }

    // MARK: - Channel list

    /// Loads the channel list saved from an earlier download (once).
    func loadSavedChannelList() {
        guard !savedChannelListLoaded else { return }
        savedChannelListLoaded = true
        if let saved = ChannelListStore.load(serverID: id), channelListDate == nil {
            channelListRows = saved.channels.map(ChannelListRow.init)
            channelListDate = saved.date
        }
    }

    /// Asks the server for its channel list (LIST).
    func requestChannelList() {
        send([IRCMessage(command: "LIST")], noteIn: NetworkState.serverBufferID)
    }

    /// Called by Wi-Fi/wake handling.
    func networkMayHaveChanged() {
        guard let session else { return }
        Task { await session.networkMayHaveChanged() }
    }

    // MARK: - Input

    /// Runs a typed line in `bufferID` of this server.
    func execute(_ input: String, in bufferID: String?) {
        let buffer = state.buffer(id: bufferID)
        let target = buffer?.kind == .server ? nil : buffer?.name
        guard let command = InputParser.parse(input, target: target, isChannel: buffer?.kind == .channel) else { return }

        switch command {
        case .send(let messages):
            send(messages, noteIn: bufferID)
        case .openQuery(let nick, let messages):
            let id = state.openQuery(nick)
            onFocusRequest?(id, false)
            send(messages, noteIn: id)
        case .disconnect(let reason):
            disconnect(reason: reason)
        case .clear:
            state.clear(bufferID: bufferID)
        case .ignore(let mask):
            ignore(mask, noteIn: bufferID)
        case .unignore(let mask):
            unignore(mask, noteIn: bufferID)
        case .close:
            close(bufferID: bufferID)
        case .help:
            for line in InputParser.helpLines {
                state.appendNote(line, bufferID: bufferID)
            }
        case .error(let text):
            state.appendNote(text, isError: true, bufferID: bufferID)
        }
    }

    func changeNickname(to nickname: String) {
        let nick = nickname.trimmingCharacters(in: .whitespaces)
        guard !nick.isEmpty else { return }
        if isConnected {
            send([IRCMessage(command: "NICK", params: [nick])], noteIn: nil)
        }
        var updated = settings
        updated.nickname = nick
        update(updated, connectNow: false)
    }

    /// Leaves (if needed) and closes a channel or query window.
    func close(bufferID: String?) {
        guard let buffer = state.buffer(id: bufferID), buffer.kind != .server else { return }
        if buffer.kind == .channel, buffer.isJoined {
            send([IRCMessage(command: "PART", params: [buffer.name])], noteIn: nil)
        }
        state.removeBuffer(id: buffer.id)
        forgetSavedChannel(buffer.name)
        rememberOpenChannels()
        memberCache[buffer.id] = nil
        MessageLogCache.removeLog(for: BufferRef(serverID: id, bufferID: buffer.id))
        onFocusRequest?(NetworkState.serverBufferID, false)
    }

    func clear(bufferID: String?) {
        state.clear(bufferID: bufferID)
    }

    // MARK: - Private

    private func send(_ messages: [IRCMessage], noteIn bufferID: String?) {
        guard !messages.isEmpty else { return }
        if isDemo {
            // Show what you typed as if it was sent; nothing leaves the Mac.
            for message in messages { state.apply(.sent(message)) }
            return
        }
        guard let session, isConnected else {
            state.appendNote("Not connected to \(settings.displayName). Use Server → Connect first.", isError: true, bufferID: bufferID)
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

    // MARK: - Logs

    /// On the first connect: fill channels you'll join, and conversations from
    /// the last 3 days, with their last lines from the logs.
    private func restoreHistoryIfNeeded() async {
        guard !historyRestored else { return }
        historyRestored = true
        let count = LogSettings.restoreCount
        guard count > 0, settings.saveLogs, let logStore else { return }
        let server = id.uuidString
        var buffers: [(name: String, isChannel: Bool)] = (settings.joinList + settings.savedChannels).map { ($0, true) }
        let recent = await logStore.recentBuffers(server: server, since: Date().addingTimeInterval(-3 * 86_400), limit: 20)
        for summary in recent where !state.isChannelName(summary.bufferName) {
            buffers.append((summary.bufferName, false))
        }
        for (name, isChannel) in buffers {
            let entries = await logStore.recent(server: server, buffer: IRCCase.fold(name), limit: count)
            let lines = entries.compactMap { entry -> ChatLine? in
                guard let kind = ChatLine.Kind(rawValue: entry.kind) else { return nil }
                return ChatLine(id: 0, date: entry.date, kind: kind, nick: entry.nick, text: entry.text, isSelf: entry.isSelf)
            }
            state.restoreHistory(bufferName: name, isChannel: isChannel, lines: lines)
        }
    }

    /// Once per launch, after the logs: the unread counts saved when Citron last quit.
    private func restoreUnreadIfNeeded() {
        guard !unreadRestored else { return }
        unreadRestored = true
        let before = state.restoredUnreadVersion
        state.restoreUnread(UnreadStore.load(server: id))
        if state.restoredUnreadVersion != before { onCountsRestored?() }
    }

    /// Saves lines added since the last event (not the server window, not local notes).
    private func saveNewLines() {
        let appended = state.drainAppendedLines()
        guard settings.saveLogs, let logStore, !appended.isEmpty else { return }
        let server = id.uuidString
        let entries = appended.compactMap { item -> LogEntry? in
            guard item.bufferKind != .server, item.line.kind != .info, item.line.kind != .error else { return nil }
            return LogEntry(
                server: server,
                buffer: item.bufferID,
                bufferName: item.bufferName,
                date: item.line.date,
                kind: item.line.kind.rawValue,
                nick: item.line.nick,
                text: item.line.text,
                isSelf: item.line.isSelf,
                isHighlight: item.line.isHighlight
            )
        }
        guard !entries.isEmpty else { return }
        Task { await logStore.append(entries) }
    }

    /// After Server Properties: lists newly saved channels, and removes ones
    /// taken off the list (unless you're in them).
    private func syncSavedChannels(previous: Set<String>) {
        for channel in settings.savedChannels {
            state.addChannel(channel)
        }
        let current = Set(settings.savedChannels.map(IRCCase.fold))
        for id in previous.subtracting(current) {
            guard let buffer = state.buffer(id: id), buffer.kind == .channel, !buffer.isJoined else { continue }
            state.removeBuffer(id: id)
            memberCache[id] = nil
        }
    }

    /// A closed channel no longer stays in the sidebar.
    private func forgetSavedChannel(_ name: String) {
        let folded = IRCCase.fold(name)
        guard settings.savedChannels.contains(where: { IRCCase.fold($0) == folded }) else { return }
        var updated = settings
        updated.savedChannels.removeAll { IRCCase.fold($0) == folded }
        settings = updated
        onSettingsChange?(updated)
    }

    /// Remembers which channels are open, so the next launch rejoins them.
    private func rememberOpenChannels() {
        let open = state.channelsToRejoin
        guard Set(open.map(IRCCase.fold)) != Set(settings.rememberedChannels.map(IRCCase.fold)) else { return }
        var updated = settings
        updated.rememberedChannels = open
        settings = updated
        onSettingsChange?(updated)
    }

    private func handle(_ event: SessionEvent, from session: IRCSession) {
        let previousHighlight = state.lastHighlight?.sequence
        let previousRestored = state.restoredUnreadVersion
        defer {
            // A channel created on JOIN may just have received its saved counts.
            if state.restoredUnreadVersion != previousRestored { onCountsRestored?() }
        }
        let previousLists = state.channelListProgress.completedCount
        state.apply(event)
        let progress = state.channelListProgress
        if progress.isLoading != channelListProgress.isLoading
            || progress.completedCount != channelListProgress.completedCount
            || progress.receivedCount - channelListProgress.receivedCount >= 200 {
            channelListProgress = progress
        }
        if state.channelListProgress.completedCount != previousLists {
            let saved = SavedChannelList(date: Date(), channels: state.lastChannelList)
            channelListRows = saved.channels.map(ChannelListRow.init)
            channelListDate = saved.date
            savedChannelListLoaded = true
            let serverID = id
            Task.detached(priority: .utility) {
                ChannelListStore.save(saved, serverID: serverID)
            }
        }
        for chatEvent in state.drainEvents() {
            onEvent?(chatEvent)
        }
        if let highlight = state.lastHighlight, highlight.sequence != previousHighlight {
            onHighlight?(highlight)
        }
        saveNewLines()
        if case .message(let message) = event, ["JOIN", "PART", "KICK"].contains(message.command) {
            rememberOpenChannels()
        }

        switch event {
        case .connecting(let attempt):
            status = attempt > 1 ? "Reconnecting…" : "Connecting…"
            isReconnecting = false
            isOnline = false
        case .connected:
            status = "Connected, signing in…"
        case .registered(let nickname):
            status = "Online as \(nickname)"
            isOnline = true
            onEvent?(ChatEvent(
                kind: .loggedIn, bufferID: NetworkState.serverBufferID, bufferName: settings.displayName,
                nick: nil, text: "Online as \(nickname)", date: Date()
            ))
            if settings.invisible {
                Task { await session.send(IRCMessage(command: "MODE", params: [nickname, "+i"])) }
            }
        case .readyToJoin:
            rejoinChannels(using: session)
            runLoginCommands()
        case .nicknameChanged(let nickname):
            status = "Online as \(nickname)"
        case .disconnected(let reason, let retryIn):
            if isOnline {
                onEvent?(ChatEvent(
                    kind: .disconnected, bufferID: NetworkState.serverBufferID, bufferName: settings.displayName,
                    nick: nil, text: reason ?? "Disconnected", date: Date()
                ))
            }
            isOnline = false
            isReconnecting = retryIn != nil
            status = retryIn.map { "Offline, retrying in \($0.components.seconds)s" } ?? "Not connected"
        case .fatal(let reason):
            isOnline = false
            status = reason
        case .message(let message):
            if message.command == "JOIN",
               let channel = message.params.first,
               let nick = message.source?.nick,
               IRCCase.fold(nick) == IRCCase.fold(state.nickname) {
                onFocusRequest?(IRCCase.fold(channel), true)
                // Ask for the channel's modes (for the title bar and Mode…).
                Task { await session.send(IRCMessage(command: "MODE", params: [channel])) }
            }
            if message.command == "366", message.params.count >= 2 { // end of NAMES
                applyChannelSetup(message.params[1], using: session)
                askWhoIsAway(in: message.params[1], using: session)
            }
        default:
            break
        }

        if let focus = pendingFocus, state.buffer(id: IRCCase.fold(focus)) != nil {
            onFocusRequest?(IRCCase.fold(focus), false)
            pendingFocus = nil
        }
    }

    /// After a reconnect, join the channels the user was in (autojoin ones are
    /// already handled by the session).
    private func rejoinChannels(using session: IRCSession) {
        let autojoin = Set(session.config.autojoin.map(IRCCase.fold))
        let channels = state.channelsToRejoin.filter { !autojoin.contains(IRCCase.fold($0)) }
        guard let message = SessionCore.joinMessage(channels, keys: settings.channelKeys) else { return }
        Task { await session.send(message) }
    }

    /// "Perform commands on login": each line is run as if typed in the
    /// server window ("/" is added if missing).
    private func runLoginCommands() {
        for line in settings.loginCommands {
            let command = line.trimmingCharacters(in: .whitespaces)
            guard !command.isEmpty else { continue }
            execute(command.hasPrefix("/") ? command : "/" + command, in: NetworkState.serverBufferID)
        }
    }

    private func sessionEnded() {
        session = nil
        isRunning = false
        isReconnecting = false
        isOnline = false
        status = "Not connected"
        if restartAfterStop {
            restartAfterStop = false
            connect()
        }
    }
}
