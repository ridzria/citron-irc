import AppKit
import Foundation
import Observation
import IRCKit
import LogKit
import SessionKit

/// Identifies one window in the sidebar: a buffer of a server.
struct BufferRef: Hashable {
    let serverID: UUID
    let bufferID: String
}

/// App state: the server list, what's selected, input history, and the
/// window/menu state. Each server's chat lives in its `ServerConnection`.
@MainActor
@Observable
final class AppModel {
    /// The app's model, for the app delegate (quit confirmation).
    static weak var current: AppModel?

    /// Small text prompts opened from the menus (LimeChat style).
    enum Prompt: String, Identifiable {
        case nickname, join, topic
        var id: String { rawValue }
    }

    /// Channel → Add Channel… / Channel Properties….
    struct ChannelEditor: Identifiable {
        let id = UUID()
        let serverID: UUID
        let isNew: Bool
        var name: String
        var key: String
        var autoJoin: Bool
        var setup: ChannelSetup
    }

    /// The server properties sheet: adding a new server or editing one.
    struct Editor: Identifiable {
        var settings: ServerSettings
        var isNew: Bool
        var id: UUID { settings.id }
    }

    private(set) var servers: [ServerConnection] = []
    var selection: BufferRef? {
        didSet { syncActiveBuffers() }
    }

    // Window state, shared with the menu bar.
    var isShowingMembers = true
    var prompt: Prompt?
    var editor: Editor?
    var serverPendingDeletion: ServerConnection?
    /// Server → Import from LimeChat… sheet.
    var isShowingLimeChatImport = false
    /// Set to a server ID to open its Channel List window (ContentView opens it).
    var channelListToOpen: UUID?
    /// View → Mark Scrollback: per window, the last line when it was marked.
    private(set) var marks: [BufferRef: Int] = [:]
    /// Changes on View → Go To Mark (the message log scrolls to the mark).
    private(set) var markJumpID = 0
    /// Channel → Mode… sheet.
    var isShowingModeEditor = false
    /// Channel → Add Channel… / Channel Properties… sheet.
    var channelEditor: ChannelEditor?
    /// Channel → Delete Channel asks first.
    var channelPendingDeletion: String?
    /// The Mentions window: recent highlights and private messages, newest first.
    private(set) var mentions: [Mention] = []
    /// Set to true to open the Mentions window (ContentView opens it).
    var mentionsRequested = false
    /// First launch with no servers: the welcome sheet.
    var isShowingWelcome = false
    /// Help window: the page to show, and a flag to open it (ContentView opens it).
    var helpPage: String?
    var helpRequested = false
    /// macOS is blocking Citron's notifications (bar above the messages).
    private(set) var showNotificationsBlockedBar = false
    @ObservationIgnored private var notificationsBarDismissed = false
    /// The paste dialog (multi-line paste, or Edit → Paste Dialog…): the text to send.
    var pasteText: String?
    /// Edit → Find… / Find Next / Find Previous, for the message log.
    private(set) var findCommand: FindCommand?

    @ObservationIgnored private var history = InputHistory()
    @ObservationIgnored private var completer = NickCompleter()
    @ObservationIgnored private let pathWatcher = NetworkPathWatcher()
    @ObservationIgnored private var networkAvailable: Bool?
    @ObservationIgnored private var wakeObserver: NSObjectProtocol?
    @ObservationIgnored private var checkConnectionsTask: Task<Void, Never>?
    @ObservationIgnored private var activeObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var highlightObserver: NSObjectProtocol?
    @ObservationIgnored private let notifier = Notifier()
    /// Chat logs (nil if the database couldn't be opened; Citron still works).
    @ObservationIgnored let logStore: LogStore? = AppLogStore.shared
    /// Set to true to open the Search All Logs window (ContentView opens it).
    var logSearchRequested = false
    /// While Citron is in the background nothing counts as "being read".
    @ObservationIgnored private var isAppActive = true

    init() {
        if DemoData.isActive {
            // Demo mode: made-up servers for screenshots; nothing is loaded or saved.
            for demo in DemoData.servers() {
                let connection = makeConnection(demo.settings)
                connection.logStore = nil
                connection.loadDemo(demo.state)
                servers.append(connection)
                // Newest first, with the same times as the chat lines.
                for item in demo.mentions.sorted(by: { $0.date > $1.date }) {
                    mentions.append(Mention(
                        ref: BufferRef(serverID: connection.id, bufferID: item.bufferID),
                        serverName: demo.settings.displayName, bufferName: item.bufferID, nick: item.nick,
                        text: item.text, date: item.date, isPrivate: item.isPrivate
                    ))
                }
            }
        } else {
            for settings in ServerStore.load() {
                servers.append(makeConnection(settings))
            }
        }
        if DemoData.isActive, let first = servers.first {
            selection = BufferRef(serverID: first.id, bufferID: "#citron")
        } else if let first = servers.first {
            selection = BufferRef(serverID: first.id, bufferID: NetworkState.serverBufferID)
        } else {
            isShowingWelcome = true
        }
        syncActiveBuffers() // didSet doesn't run inside init
        watchSystem()
        notifier.onOpen = { [weak self] ref in
            self?.selection = ref
        }
        notifier.requestPermission()
        Self.current = self
        // After the permission question has had a moment.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            self?.checkNotificationPermission()
        }
        highlightObserver = NotificationCenter.default.addObserver(
            forName: .citronHighlightWordsChanged, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                let words = HighlightSettings.words
                self?.servers.forEach { $0.setHighlightWords(words) }
            }
        }
        for server in servers where server.settings.autoConnect && server.settings.isComplete {
            server.connect()
        }
    }

    // MARK: - Selection

    var selectedServer: ServerConnection? {
        guard let selection else { return nil }
        return servers.first { $0.id == selection.serverID }
    }

    var selectedBuffer: ChatBuffer? {
        selectedServer?.state.buffer(id: selection?.bufferID)
    }

    var isInChannel: Bool {
        selectedBuffer?.kind == .channel && selectedBuffer?.isJoined == true
    }

    var canSend: Bool {
        selectedServer?.isConnected == true
    }

    // MARK: - Servers

    func connectSelected() {
        guard let server = selectedServer else { return }
        if server.settings.isComplete {
            server.connect()
        } else {
            editSelectedServer()
        }
    }

    func disconnectSelected() {
        selectedServer?.disconnect()
    }

    func addServer(from preset: ServerSettings = .libera) {
        var settings = preset
        settings.id = UUID()
        if let nick = servers.first?.settings.nickname, settings.nickname.isEmpty {
            settings.nickname = nick
        }
        editor = Editor(settings: settings, isNew: true)
    }

    func editSelectedServer() {
        guard let server = selectedServer else { return }
        editor = Editor(settings: server.settings, isNew: false)
    }

    func copySelectedServer() {
        guard let server = selectedServer else { return }
        let copy = server.settings.duplicated()
        Keychain.setPassword(Keychain.password(for: server.settings.serverPasswordKey), for: copy.serverPasswordKey)
        Keychain.setPassword(Keychain.password(for: server.settings.nicknamePasswordKey), for: copy.nicknamePasswordKey)
        Keychain.setPassword(Keychain.password(for: server.settings.proxyPasswordKey), for: copy.proxyPasswordKey)
        let connection = makeConnection(copy)
        servers.append(connection)
        saveServers()
        selection = BufferRef(serverID: connection.id, bufferID: NetworkState.serverBufferID)
        editor = Editor(settings: copy, isNew: false)
    }

    /// Server → Delete Server… asks first; this does the deleting.
    func deleteServer(_ server: ServerConnection) {
        server.disconnect(reason: nil)
        Keychain.setPassword(nil, for: server.settings.serverPasswordKey)
        Keychain.setPassword(nil, for: server.settings.nicknamePasswordKey)
        Keychain.setPassword(nil, for: server.settings.proxyPasswordKey)
        ChannelListStore.delete(serverID: server.id)
        MessageLogCache.removeLogs(forServer: server.id)
        servers.removeAll { $0.id == server.id }
        saveServers()
        if selection?.serverID == server.id {
            selection = servers.first.map { BufferRef(serverID: $0.id, bufferID: NetworkState.serverBufferID) }
        }
        serverPendingDeletion = nil
    }

    /// True if a server with this host and nickname is already in the list.
    func hasServer(host: String, nickname: String) -> Bool {
        servers.contains {
            $0.settings.host.lowercased() == host.lowercased()
                && IRCCase.fold($0.settings.nickname) == IRCCase.fold(nickname)
        }
    }

    // MARK: - Help menu

    static let websiteURL = URL(string: "https://citronirc.com/")!
    /// Help → Support Citron…: the Ko-fi tip page (free, optional, never nags).
    static let supportURL = URL(string: "https://ko-fi.com/ridzria")!
    static let repositoryURL = URL(string: "https://github.com/ridzria/citron-irc")!

    /// Help → Citron Help / Keyboard Shortcuts: opens the help window on a page.
    func showHelp(_ page: String = "index.html") {
        helpPage = page
        helpRequested = true
    }

    /// Help → What's New: the changelog on GitHub.
    func showWhatsNew() {
        NSWorkspace.shared.open(Self.repositoryURL.appending(path: "blob/main/CHANGELOG.md"))
    }

    /// Help → Report a Bug…: a new GitHub issue with the versions filled in
    /// (nothing else from this Mac is included).
    func reportBug() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let body = [
            "**Citron:** \(version) (\(build))",
            "**macOS:** \(system.majorVersion).\(system.minorVersion).\(system.patchVersion)",
            "",
            "**What happened?**",
            "",
            "",
            "**What did you expect?**",
            "",
            "",
            "**Steps to reproduce**",
            "1. ",
        ].joined(separator: "\n")
        var components = URLComponents(url: Self.repositoryURL.appending(path: "issues/new"), resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "body", value: body)]
        if let url = components?.url {
            NSWorkspace.shared.open(url)
        }
    }

    /// Help → Join #citron on Libera.Chat: joins on your Libera server, or
    /// offers to add Libera with #citron if you don't have it.
    func joinSupportChannel() {
        if let libera = servers.first(where: { $0.settings.host.lowercased().hasSuffix("libera.chat") }) {
            selection = BufferRef(serverID: libera.id, bufferID: NetworkState.serverBufferID)
            if libera.isConnected {
                libera.joinAndShow("#citron")
            } else {
                var settings = libera.settings
                if !settings.joinList.contains(where: { IRCCase.fold($0) == "#citron" }) {
                    settings.setChannel("#citron", key: "", autoJoin: true, setup: ChannelSetup())
                }
                libera.update(settings, connectNow: true)
            }
        } else {
            var preset = ServerSettings.libera
            preset.channels = "#citron"
            addServer(from: preset)
        }
    }

    /// The welcome sheet's "Connect": adds the server and connects.
    func addConfiguredServer(_ settings: ServerSettings, nicknamePassword: String) {
        isShowingWelcome = false
        Keychain.setPassword(nicknamePassword, for: settings.nicknamePasswordKey)
        let connection = makeConnection(settings)
        servers.append(connection)
        saveServers()
        selection = BufferRef(serverID: connection.id, bufferID: NetworkState.serverBufferID)
        connection.connect()
    }

    /// Adds servers read from LimeChat (with the import assistant's TLS and
    /// password choices already applied). With `connect`, connects them.
    func importLimeChatServers(_ imported: [LimeChatServer], connect: Bool) {
        isShowingLimeChatImport = false
        var firstAdded: ServerConnection?
        for item in imported {
            var settings = ServerSettings()
            settings.name = item.name
            settings.host = item.host
            settings.port = item.port
            settings.useTLS = item.useTLS
            settings.nickname = item.nickname
            if !item.realname.isEmpty { settings.realname = item.realname }
            settings.channels = item.autoJoinChannels.joined(separator: " ")
            settings.savedChannels = item.otherChannels
            settings.channelKeys = item.channelKeys
            settings.username = item.username
            settings.alternateNicknames = item.alternateNicknames
            settings.quitMessage = item.leavingComment
            settings.loginCommands = item.loginCommands
            settings.invisible = item.invisible
            settings.ignores = item.ignores
            if let encoding = item.fallbackEncoding, encoding != String.Encoding.utf8.rawValue {
                settings.fallbackEncoding = encoding
            }
            settings.useSASL = item.useSASL
            settings.autoConnect = item.autoConnect
            Keychain.setPassword(item.serverPassword, for: settings.serverPasswordKey)
            Keychain.setPassword(item.nicknamePassword, for: settings.nicknamePasswordKey)
            let connection = makeConnection(settings)
            servers.append(connection)
            firstAdded = firstAdded ?? connection
        }
        guard let firstAdded else { return }
        saveServers()
        selection = BufferRef(serverID: firstAdded.id, bufferID: NetworkState.serverBufferID)
        if connect {
            for server in servers.suffix(imported.count) where server.settings.isComplete {
                server.connect()
            }
        }
    }

    /// Disconnects every server (quitting Citron).
    func disconnectAll() {
        for server in servers where server.isRunning {
            server.disconnect()
        }
    }

    var hasMark: Bool {
        selection.map { marks[$0] != nil } ?? false
    }

    /// View → Mark Scrollback: a line after the newest message, so you can see
    /// where you stopped reading.
    func markScrollback() {
        guard let ref = selection, let last = selectedBuffer?.lines.last?.id else { return }
        marks[ref] = last
    }

    func clearMark() {
        guard let ref = selection else { return }
        marks[ref] = nil
    }

    func goToMark() {
        guard hasMark else { return }
        markJumpID += 1
    }

    // MARK: - Channels (Add / Properties / Delete)

    func addChannel() {
        guard let server = selectedServer else { return }
        channelEditor = ChannelEditor(
            serverID: server.id, isNew: true, name: "#", key: "", autoJoin: true,
            setup: ChannelSetup(modes: "+nt", topic: "")
        )
    }

    func editSelectedChannel() {
        guard let server = selectedServer, let buffer = selectedBuffer, buffer.kind == .channel else { return }
        let settings = server.settings
        let folded = IRCCase.fold(buffer.name)
        let autoJoin = settings.joinList.contains { IRCCase.fold($0) == folded }
        channelEditor = ChannelEditor(
            serverID: server.id, isNew: false, name: buffer.name,
            key: settings.channelKeys[folded] ?? "", autoJoin: autoJoin,
            setup: settings.channelSetup[folded] ?? ChannelSetup()
        )
    }

    /// Saves Channel Properties. A new channel is joined straight away when
    /// "Join on connect" is on and the server is connected; otherwise it's listed.
    func saveChannel(_ editor: ChannelEditor) {
        channelEditor = nil
        guard let server = servers.first(where: { $0.id == editor.serverID }),
              let name = ServerSettings.parseChannels(editor.name).first, name.count > 1 else { return }
        var settings = server.settings
        settings.setChannel(name, key: editor.key, autoJoin: editor.autoJoin, setup: editor.setup)
        server.update(settings, connectNow: false)
        if editor.isNew {
            if editor.autoJoin, server.isConnected {
                server.join(channel: name)
            } else {
                server.listChannel(name)
            }
            selection = BufferRef(serverID: server.id, bufferID: IRCCase.fold(name))
        }
    }

    /// Channel → Delete Channel: asks first (ContentView shows the question).
    func confirmDeleteSelectedChannel() {
        guard selectedBuffer?.kind == .channel else { return }
        channelPendingDeletion = selectedBuffer?.name
    }

    /// Leaves the selected channel and removes it from the server's list.
    func deleteSelectedChannel() {
        channelPendingDeletion = nil
        guard let server = selectedServer, let buffer = selectedBuffer, buffer.kind == .channel else { return }
        var settings = server.settings
        settings.removeChannel(buffer.name)
        server.update(settings, connectNow: false)
        server.close(bufferID: buffer.id)
    }

    // MARK: - Paste dialog

    /// Edit → Paste Dialog…: the clipboard text, to check before sending.
    func showPasteDialog() {
        guard canSend, selectedBuffer != nil else { return }
        pasteText = NSPasteboard.general.string(forType: .string) ?? ""
    }

    /// Sends pasted text one line at a time (0.5 s apart, so the server
    /// doesn't disconnect you for flooding). A line that starts with a
    /// command Citron knows ("/msg ChanServ …", "/topic …") runs as that
    /// command, as if typed; "//text" sends "/text" as a message; any other
    /// line (including "/usr/bin/…") is sent as a message.
    func sendPasted(_ text: String) {
        pasteText = nil
        guard let server = selectedServer, let buffer = selectedBuffer else { return }
        let lines = Self.pasteLines(text)
        let target = buffer.name
        let bufferID = buffer.id
        let isServerWindow = buffer.kind == .server
        Task { @MainActor in
            for (index, line) in lines.enumerated() {
                if index > 0 { try? await Task.sleep(for: .milliseconds(500)) }
                switch Self.pastedLineAction(line) {
                case .command:
                    server.execute(line, in: bufferID)
                case .message(let message):
                    // The server window has no one to send text to.
                    guard !isServerWindow else { continue }
                    server.sendRaw(IRCMessage(command: "PRIVMSG", params: [target, message]), noteIn: bufferID)
                }
            }
        }
    }

    enum PastedLine: Equatable {
        case command
        case message(String)
    }

    /// What a pasted line does (see `sendPasted`).
    static func pastedLineAction(_ line: String) -> PastedLine {
        if line.hasPrefix("//") { return .message(String(line.dropFirst())) }
        guard line.hasPrefix("/") else { return .message(line) }
        let name = line.dropFirst().prefix { !$0.isWhitespace }.lowercased()
        return CommandCatalog.info(for: name) != nil ? .command : .message(line)
    }

    /// The lines a paste sends: blank lines dropped, trailing spaces trimmed.
    static func pasteLines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { String($0).replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression) }
            .filter { !$0.isEmpty }
    }

    /// Channel → Mode…: sends the changes as one MODE message.
    func applyModes(_ desired: ChannelModes) {
        isShowingModeEditor = false
        guard let server = selectedServer, let buffer = selectedBuffer, buffer.kind == .channel,
              let message = buffer.modes.change(to: desired, channel: buffer.name) else { return }
        server.sendRaw(message, noteIn: buffer.id)
    }

    /// View → Mark All as Read.
    func markAllAsRead() {
        for server in servers {
            server.markAllAsRead()
        }
        updateDockBadge()
    }

    // MARK: - Settings export / import

    func makeSettingsBackup() -> SettingsBackup {
        SettingsBackup(
            servers: servers.map(\.settings),
            appearance: AppearanceStore.shared.saved,
            customThemes: AppearanceStore.shared.customThemes,
            logRestoreCount: LogSettings.restoreCount
        )
    }

    /// Adds (or, with `replace`, replaces) servers and appearance from a
    /// backup. Returns how many servers were added. Imported servers get new
    /// IDs and no passwords, and aren't connected.
    @discardableResult
    func applySettingsBackup(_ backup: SettingsBackup, replace: Bool) -> Int {
        if replace {
            for server in servers {
                deleteServer(server)
            }
        }
        var firstAdded: ServerConnection?
        var added = 0
        for var settings in backup.servers {
            guard replace || !hasServer(host: settings.host, nickname: settings.nickname) else { continue }
            settings.id = UUID()
            let connection = makeConnection(settings)
            servers.append(connection)
            firstAdded = firstAdded ?? connection
            added += 1
        }
        saveServers()
        if let firstAdded {
            selection = BufferRef(serverID: firstAdded.id, bufferID: NetworkState.serverBufferID)
        }
        AppearanceStore.shared.apply(backup.appearance, themes: backup.customThemes, replace: replace)
        if let count = backup.logRestoreCount {
            UserDefaults.standard.set(count, forKey: LogSettings.restoreCountKey)
        }
        return added
    }

    /// Saves the server properties sheet.
    func saveEditor(_ edited: ServerSettings, serverPassword: String, nicknamePassword: String, connectNow: Bool) {
        // Channels remembered while the sheet was open aren't in the edited copy.
        var settings = edited
        if let current = servers.first(where: { $0.id == edited.id }) {
            settings.rememberedChannels = current.settings.rememberedChannels
        }
        // A channel unticked in On Login → Join must not be rejoined just
        // because it was open last time.
        let notJoined = Set(settings.savedChannels.map(IRCCase.fold))
        settings.rememberedChannels.removeAll { notJoined.contains(IRCCase.fold($0)) }
        let passwordsChanged = serverPassword != (Keychain.password(for: settings.serverPasswordKey) ?? "")
            || nicknamePassword != (Keychain.password(for: settings.nicknamePasswordKey) ?? "")
        Keychain.setPassword(serverPassword, for: settings.serverPasswordKey)
        Keychain.setPassword(nicknamePassword, for: settings.nicknamePasswordKey)
        editor = nil

        if let server = servers.first(where: { $0.id == settings.id }) {
            if passwordsChanged, connectNow, settings == server.settings {
                // Only a password changed: (re)connect so it is used.
                server.reconnect()
            } else {
                server.update(settings, connectNow: connectNow)
            }
            selection = BufferRef(serverID: server.id, bufferID: selection?.serverID == server.id ? (selection?.bufferID ?? NetworkState.serverBufferID) : NetworkState.serverBufferID)
        } else {
            let connection = makeConnection(settings)
            servers.append(connection)
            saveServers()
            selection = BufferRef(serverID: connection.id, bufferID: NetworkState.serverBufferID)
            if connectNow { connection.connect() }
        }
    }

    // MARK: - Input

    /// Text typed in the input box: remembered for ↑/↓, then run.
    func submit(_ input: String) {
        history.add(input)
        completer.reset()
        if input.trimmingCharacters(in: .whitespaces).lowercased() == "/list" {
            requestChannelList()
            return
        }
        selectedServer?.execute(input, in: selection?.bufferID)
    }

    func historyPrevious(current: String) -> String? {
        history.previous(current: current)
    }

    func historyNext() -> String? {
        history.next()
    }

    func complete(_ text: String) -> String? {
        guard let server = selectedServer else { return nil }
        let members = server.state.sortedMembers(in: selection?.bufferID).map(\.nick)
        let channels = server.state.buffers.filter { $0.kind == .channel }.map(\.name)
        let queryNick = selectedBuffer?.kind == .query ? [selectedBuffer?.name ?? ""] : []
        return completer.complete(text, candidates: members + channels + queryNick)
    }

    func inputChanged() {
        completer.reset()
    }

    // MARK: - Find

    func find(_ action: NSTextFinder.Action) {
        findCommand = FindCommand(id: (findCommand?.id ?? 0) + 1, action: action)
    }

    // MARK: - Member list

    /// Double-click or right-click on a name in the member list.
    func memberAction(_ action: MemberAction, nick: String, in ref: BufferRef) {
        guard let server = servers.first(where: { $0.id == ref.serverID }) else { return }
        let run = { (command: String) in server.execute(command, in: ref.bufferID) }
        switch action {
        case .query: run("/query \(nick)")
        case .whois: run("/whois \(nick)")
        case .copy:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(nick, forType: .string)
        case .insert:
            NotificationCenter.default.post(name: .citronTypeIntoInput, object: nil, userInfo: ["text": "\(nick): "])
        case .ctcpVersion: run("/ctcp \(nick) VERSION")
        case .ctcpPing: run("/ctcp \(nick) PING")
        case .ctcpTime: run("/ctcp \(nick) TIME")
        case .op: run("/op \(nick)")
        case .deop: run("/deop \(nick)")
        case .voice: run("/voice \(nick)")
        case .devoice: run("/devoice \(nick)")
        case .kick: run("/kick \(nick)")
        case .ban: run("/ban \(nick)")
        case .kickban: run("/kickban \(nick)")
        case .ignore: run("/ignore \(nick)")
        case .unignore: run("/unignore \(nick)")
        }
    }

    // MARK: - Channel menu

    func changeNickname(to nickname: String) {
        selectedServer?.changeNickname(to: nickname)
    }

    func join(_ channels: String) {
        selectedServer?.execute("/join \(channels)", in: selection?.bufferID)
    }

    func setTopic(_ topic: String) {
        guard isInChannel else { return }
        selectedServer?.execute("/topic \(topic)", in: selection?.bufferID)
    }

    func leaveSelectedChannel() {
        guard isInChannel else { return }
        selectedServer?.execute("/part", in: selection?.bufferID)
    }

    /// Server → Channel List… (⌘L) and plain `/list`: open the Channel List window.
    func requestChannelList() {
        guard let server = selectedServer else { return }
        channelListToOpen = server.id
    }

    func clearSelectedBuffer() {
        selectedServer?.clear(bufferID: selection?.bufferID)
    }

    func closeSelectedBuffer() {
        selectedServer?.close(bufferID: selection?.bufferID)
    }

    // MARK: - Private

    private func makeConnection(_ settings: ServerSettings) -> ServerConnection {
        let connection = ServerConnection(settings: settings)
        let serverID = connection.id
        connection.logStore = logStore
        connection.onSettingsChange = { [weak self] _ in
            self?.saveServers()
        }
        connection.onFocusRequest = { [weak self] bufferID, onlyFromServerWindow in
            self?.focus(serverID: serverID, bufferID: bufferID, onlyFromServerWindow: onlyFromServerWindow)
        }
        connection.onHighlight = { [weak self] highlight in
            self?.highlighted(highlight, serverID: serverID)
        }
        connection.onEvent = { [weak self] event in
            self?.handle(event, serverID: serverID)
        }
        connection.onCountsRestored = { [weak self] in
            self?.updateDockBadge()
        }
        return connection
    }

    private func focus(serverID: UUID, bufferID: String, onlyFromServerWindow: Bool) {
        if onlyFromServerWindow {
            guard selection == BufferRef(serverID: serverID, bufferID: NetworkState.serverBufferID) else { return }
        }
        selection = BufferRef(serverID: serverID, bufferID: bufferID)
    }

    private func saveServers() {
        guard !DemoData.isActive else { return }
        ServerStore.save(servers.map(\.settings))
    }

    private func syncActiveBuffers() {
        for server in servers {
            let isLookingAtIt = isAppActive && server.id == selection?.serverID
            server.setActiveBuffer(isLookingAtIt ? selection?.bufferID : nil)
        }
        updateDockBadge()
    }

    // MARK: - Notifications and Dock badge

    /// Mentions and private messages: the Dock badge. (Notifications and
    /// sounds come from `handle(_:serverID:)`.)
    private func highlighted(_ highlight: HighlightEvent, serverID: UUID) {
        updateDockBadge()
    }

    /// Settings → Notifications → Events: notification, sound, Dock bounce,
    /// join when invited; and the Mentions window.
    private func handle(_ event: ChatEvent, serverID: UUID) {
        // Old lines replayed by a bouncer or history don't notify.
        guard Date().timeIntervalSince(event.date) < 300,
              let server = servers.first(where: { $0.id == serverID }) else { return }
        let serverName = server.settings.displayName
        // An invitation opens the server window (you're not in that channel yet).
        let ref = BufferRef(
            serverID: serverID,
            bufferID: event.kind == .invited ? NetworkState.serverBufferID : event.bufferID
        )
        let nick = event.nick ?? "Someone"

        switch event.kind {
        case .highlight, .newPrivateMessage, .privateMessage:
            mentions.insert(Mention(
                ref: ref, serverName: serverName, bufferName: event.bufferName, nick: nick,
                text: event.text, date: event.date, isPrivate: event.kind != .highlight
            ), at: 0)
            if mentions.count > 500 { mentions.removeLast(mentions.count - 500) }
            if event.kind != .highlight, EventSettings.bounceOnPrivateMessage, !isAppActive {
                NSApp.requestUserAttention(.informationalRequest)
            }
        case .invited:
            if EventSettings.joinWhenInvited {
                server.join(channel: event.bufferName)
            }
        default:
            break
        }

        // Skip only what's on screen right now. Being kicked or invited always
        // notifies: you need to act on it.
        if isLookingAtMainWindow, selection == ref, event.kind != .kicked, event.kind != .invited { return }
        let setting = EventSettings.setting(for: event.kind)
        let quiet = isAppActive && EventSettings.quietWhileActive
        if setting.notify, !quiet {
            notifier.post(title: Self.notificationTitle(event, nick: nick, serverName: serverName),
                          body: Self.notificationBody(event, nick: nick), ref: ref, sound: setting.sound)
        } else if !quiet {
            EventSettings.play(setting.sound)
        }
    }

    private static func notificationTitle(_ event: ChatEvent, nick: String, serverName: String) -> String {
        switch event.kind {
        case .highlight, .channelMessage, .channelNotice: "\(nick) in \(event.bufferName) (\(serverName))"
        case .newPrivateMessage, .privateMessage, .privateNotice: "\(nick) (\(serverName))"
        case .kicked: "Kicked from \(event.bufferName) (\(serverName))"
        case .invited: "\(nick) invited you to \(event.bufferName)"
        case .loggedIn: "Connected to \(serverName)"
        case .disconnected: "Disconnected from \(serverName)"
        }
    }

    private static func notificationBody(_ event: ChatEvent, nick: String) -> String {
        switch event.kind {
        case .kicked: event.text.isEmpty ? "by \(nick)" : "by \(nick): \(event.text)"
        case .invited: "Type /join \(event.bufferName) to join."
        default: event.text
        }
    }

    /// Citron is in front *and* its main window is on screen (not minimised,
    /// hidden or covered by another app's window or Space).
    private var isLookingAtMainWindow: Bool {
        guard isAppActive, NSApp.isActive, let window = NSApp.keyWindow,
              window.identifier?.rawValue.hasPrefix("main") == true else { return false }
        return window.isVisible && !window.isMiniaturized && window.occlusionState.contains(.visible)
    }

    /// Mentions window: double-click shows that conversation.
    func showMention(_ mention: Mention) {
        selection = mention.ref
        NSApp.activate()
    }

    func clearMentions() {
        mentions = []
    }

    /// Dock badge: mentions and private messages you haven't seen yet.
    private func updateDockBadge() {
        let total = servers.reduce(0) { sum, server in
            sum + server.state.buffers.reduce(0) { $0 + $1.highlightCount }
        }
        notifier.setBadge(total)
    }

    // MARK: - Network and sleep

    private func watchSystem() {
        let watcher = pathWatcher
        Task {
            for await available in watcher.availability {
                networkAvailabilityChanged(available)
            }
        }
        let center = NotificationCenter.default
        activeObservers = [
            center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.appActiveChanged(true) }
            },
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.appActiveChanged(false) }
            },
        ]
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.checkConnectionsSoon()
            }
        }
    }

    private func appActiveChanged(_ active: Bool) {
        isAppActive = active
        syncActiveBuffers()
        if active { checkNotificationPermission() } else { saveUnreadCounts() }
    }

    /// Saves every window's unread and mention counts (on quit, and whenever
    /// Citron goes to the background), so a restart or an update keeps them.
    func saveUnreadCounts() {
        UnreadStore.save(Dictionary(uniqueKeysWithValues: servers.map { ($0.id, $0.state.unreadSnapshot) }))
    }

    private func checkNotificationPermission() {
        notifier.checkBlocked { [weak self] blocked in
            guard let self else { return }
            self.showNotificationsBlockedBar = blocked && !self.notificationsBarDismissed
        }
    }

    /// The bar's "Open Notification Settings": Citron's page in System Settings.
    func openNotificationSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") {
            NSWorkspace.shared.open(url)
        }
    }

    func dismissNotificationsBar() {
        notificationsBarDismissed = true
        showNotificationsBlockedBar = false
    }

    private func networkAvailabilityChanged(_ available: Bool) {
        let cameBack = available && networkAvailable == false
        networkAvailable = available
        if cameBack {
            checkConnectionsSoon()
        }
    }

    /// Wi-Fi back or Mac awake: reconnect waiting servers, verify the rest.
    /// Waking from sleep sends several "network changed" signals in a row
    /// while Wi-Fi settles; act once, two seconds after the last one, instead
    /// of starting a new connection attempt for each.
    private func checkConnectionsSoon() {
        checkConnectionsTask?.cancel()
        checkConnectionsTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            for server in self.servers {
                server.networkMayHaveChanged()
            }
        }
    }
}

/// Unread and mention counts per server, kept across restarts (updates
/// restart Citron too). UserDefaults, keyed by server ID.
enum UnreadStore {
    private static let key = "unread.v1"

    static func load(server: UUID) -> [String: UnreadCounts] {
        all()[server.uuidString] ?? [:]
    }

    static func save(_ snapshot: [UUID: [String: UnreadCounts]]) {
        let byID = Dictionary(uniqueKeysWithValues: snapshot.map { ($0.key.uuidString, $0.value) })
        guard let data = try? JSONEncoder().encode(byID) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private static func all() -> [String: [String: UnreadCounts]] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: [String: UnreadCounts]].self, from: data) else { return [:] }
        return decoded
    }
}
