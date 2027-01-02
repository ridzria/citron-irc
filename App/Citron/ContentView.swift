import SwiftUI
import SessionKit

/// Main window: every server and its windows in the sidebar, the selected
/// window in the middle, channel members in the inspector on the right.
struct ContentView: View {
    @Bindable var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        NavigationSplitView {
            List(selection: $model.selection) {
                ForEach(model.servers) { server in
                    Section {
                        // Row IDs include the server: every server has a "*" window
                        // and channels like #citron-test can exist on several servers.
                        ForEach(server.state.sortedBuffers.map { SidebarItem(serverID: server.id, buffer: $0) }) { item in
                            BufferRow(item: item, isServerConnected: server.isConnected)
                                .tag(item.id as BufferRef?)
                                .contextMenu { rowMenu(item: item, server: server) }
                        }
                    } header: {
                        ServerHeader(server: server, title: headerTitle(for: server))
                            .contextMenu { ServerMenu(server: server, model: model) }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 220)
            .overlay {
                if model.servers.isEmpty {
                    ContentUnavailableView {
                        Label("No servers", systemImage: "server.rack")
                    } actions: {
                        Button("Add Server…") { model.addServer() }
                    }
                }
            }
        } detail: {
            Group {
                if let server = model.selectedServer, let buffer = model.selectedBuffer {
                    BufferView(
                        ref: BufferRef(serverID: server.id, bufferID: buffer.id),
                        buffer: buffer,
                        nickname: server.state.nickname,
                        model: model
                    )
                    .id(BufferRef(serverID: server.id, bufferID: buffer.id))
                    .navigationTitle(buffer.kind == .server ? server.settings.displayName : buffer.name)
                    .navigationSubtitle(subtitle(server: server, buffer: buffer))
                } else {
                    ContentUnavailableView("No conversation selected", systemImage: "bubble.left.and.bubble.right")
                }
            }
            // A fixed ideal width for the middle column: otherwise its ideal
            // width is the topic's length on one line, and a channel with a long
            // topic squeezes the member panel to its minimum (a short topic
            // lets it grow). The user's panel width should win, not the topic.
            .frame(minWidth: 360, idealWidth: 560, maxWidth: .infinity)
            // The member panel sits outside the per-channel view, so switching
            // channels swaps its names instead of rebuilding it.
            .inspector(isPresented: Binding(
                get: { model.isShowingMembers && model.selectedBuffer?.kind == .channel },
                // Hiding it outside channels is not the user's choice: only
                // remember show/hide changes made while in a channel.
                set: { if model.selectedBuffer?.kind == .channel { model.isShowingMembers = $0 } }
            )) {
                // The width modifier sits outside the `if`, so the panel keeps
                // its width while switching channels (it used to shrink to the
                // minimum when the content was briefly empty).
                Group {
                if let server = model.selectedServer, let buffer = model.selectedBuffer, buffer.kind == .channel {
                    let ref = BufferRef(serverID: server.id, bufferID: buffer.id)
                    let ownPrefix = buffer.members[IRCCase.fold(server.state.nickname)]?.prefix ?? ""
                    MemberListView(
                        members: server.sortedMembers(in: buffer.id),
                        version: buffer.membersVersion,
                        bufferKey: ref,
                        canModerate: ownPrefix.contains { "~&@%".contains($0) },
                        ownNickname: server.state.nickname,
                        style: AppearanceStore.shared.style,
                        onAction: { action, nick in model.memberAction(action, nick: nick, in: ref) },
                        isIgnored: { nick in server.isIgnored(nick) }
                    )
                    .equatable()
                }
                }
                .inspectorColumnWidth(min: 160, ideal: 200, max: 320)
            }
        }
        .toolbar {
            ToolbarItemGroup {
                if let server = model.selectedServer {
                    if server.isRunning {
                        Button(server.isReconnecting ? "Cancel Reconnecting" : "Disconnect", systemImage: "bolt.slash") {
                            model.disconnectSelected()
                        }
                    } else {
                        Button("Connect", systemImage: "bolt") { model.connectSelected() }
                    }
                }
                Button("Server Properties", systemImage: "gearshape") { model.editSelectedServer() }
                    .disabled(model.selectedServer == nil)
                Button("Members", systemImage: "person.2") { model.isShowingMembers.toggle() }
                    .disabled(model.selectedBuffer?.kind != .channel)
            }
        }
        .sheet(item: $model.editor) { editor in
            ServerSettingsView(editor: editor) { settings, serverPassword, nicknamePassword, connectNow in
                model.saveEditor(settings, serverPassword: serverPassword, nicknamePassword: nicknamePassword, connectNow: connectNow)
            } onCancel: {
                model.editor = nil
            }
        }
        .onChange(of: model.helpRequested) { _, requested in
            guard requested else { return }
            openWindow(id: "help")
            model.helpRequested = false
        }
        .onChange(of: model.mentionsRequested) { _, requested in
            guard requested else { return }
            openWindow(id: "mentions")
            model.mentionsRequested = false
        }
        .onChange(of: model.logSearchRequested) { _, requested in
            guard requested else { return }
            openWindow(id: "log-search")
            model.logSearchRequested = false
        }
        .onChange(of: model.channelListToOpen) { _, serverID in
            guard let serverID else { return }
            openWindow(id: "channel-list", value: serverID)
            model.channelListToOpen = nil
        }
        .sheet(isPresented: $model.isShowingLimeChatImport) {
            LimeChatImportView(model: model)
        }
        .sheet(isPresented: $model.isShowingWelcome) {
            WelcomeView(model: model)
        }
        .sheet(isPresented: $model.isShowingModeEditor) {
            if let buffer = model.selectedBuffer, buffer.kind == .channel {
                ChannelModeView(channel: buffer.name, current: buffer.modes) { desired in
                    model.applyModes(desired)
                } onCancel: {
                    model.isShowingModeEditor = false
                }
            }
        }
        .sheet(item: $model.channelEditor) { editor in
            ChannelPropertiesView(editor: editor) { edited in
                model.saveChannel(edited)
            } onCancel: {
                model.channelEditor = nil
            }
        }
        .sheet(isPresented: Binding(
            get: { model.pasteText != nil },
            set: { if !$0 { model.pasteText = nil } }
        )) {
            PasteDialogView(text: model.pasteText ?? "", target: model.selectedBuffer?.name ?? "") { text in
                model.sendPasted(text)
            } onCancel: {
                model.pasteText = nil
            }
        }
        .sheet(item: $model.prompt) { prompt in
            PromptView(prompt: prompt, model: model)
        }
        .confirmationDialog(
            "Delete \(model.serverPendingDeletion?.settings.displayName ?? "server")?",
            isPresented: Binding(
                get: { model.serverPendingDeletion != nil },
                set: { if !$0 { model.serverPendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete Server", role: .destructive) {
                if let server = model.serverPendingDeletion {
                    model.deleteServer(server)
                }
            }
        } message: {
            Text("This removes the server, its windows and its saved passwords. You can't undo this.")
        }
        .confirmationDialog(
            "Delete \(model.channelPendingDeletion ?? "channel")?",
            isPresented: Binding(
                get: { model.channelPendingDeletion != nil },
                set: { if !$0 { model.channelPendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete Channel", role: .destructive) {
                model.deleteSelectedChannel()
            }
        } message: {
            Text("Citron leaves the channel and removes it from \(model.selectedServer?.settings.displayName ?? "the server")'s list, with its password and settings. You can't undo this.")
        }
    }

    /// "Libera.Chat · @alice · +nst · 42 members" in a joined channel
    /// (like LimeChat's title); otherwise the server and its status.
    private func subtitle(server: ServerConnection, buffer: ChatBuffer) -> String {
        guard buffer.kind == .channel, buffer.isJoined, server.isConnected else {
            return "\(server.settings.displayName) — \(server.status)"
        }
        let nick = server.state.nickname
        let prefix = buffer.members[IRCCase.fold(nick)]?.prefix.first.map(String.init) ?? ""
        var parts = [server.settings.displayName, prefix + nick]
        if !buffer.modes.summary.isEmpty { parts.append(buffer.modes.summary) }
        let count = buffer.members.count
        parts.append(count == 1 ? "1 member" : "\(count) members")
        return parts.joined(separator: " · ")
    }

    /// The server's name, plus the nickname when two servers share a name.
    private func headerTitle(for server: ServerConnection) -> String {
        let name = server.settings.displayName
        let sameName = model.servers.filter { $0.settings.displayName == name }.count
        let nick = server.settings.nickname
        return sameName > 1 && !nick.isEmpty ? "\(name) (\(nick))" : name
    }

    @ViewBuilder
    private func rowMenu(item: SidebarItem, server: ServerConnection) -> some View {
        if item.kind == .server {
            ServerMenu(server: server, model: model)
        } else {
            if item.kind == .channel, !item.isJoined {
                Button("Join") { server.join(channel: item.name) }
                    .disabled(!server.isConnected)
            }
            Button(item.kind == .channel && item.isJoined ? "Leave and Close" : "Close") {
                server.close(bufferID: item.bufferID)
            }
        }
    }
}

/// Right-click menu on a server, the same as LimeChat's.
private struct ServerMenu: View {
    let server: ServerConnection
    let model: AppModel

    var body: some View {
        Button("Connect") { run { model.connectSelected() } }
            .disabled(server.isRunning)
        Button("Disconnect") { run { model.disconnectSelected() } }
            .disabled(!server.isRunning || server.isReconnecting)
        Button("Cancel Reconnecting") { run { model.disconnectSelected() } }
            .disabled(!server.isReconnecting)
        Divider()
        Button("Nickname…") { run { model.prompt = .nickname } }
        Divider()
        Button("Channel List…") { run { model.requestChannelList() } }
            .disabled(!server.isConnected)
        Divider()
        Button("Add Server…") { model.addServer() }
        Button("Copy Server") { run { model.copySelectedServer() } }
        Button("Delete Server…") { run { model.serverPendingDeletion = server } }
        Divider()
        Button("Add Channel…") { run { model.prompt = .join } }
            .disabled(!server.isConnected)
        Divider()
        Button("Server Properties…") { run { model.editSelectedServer() } }
    }

    /// Selects this server first, so the action applies to it.
    private func run(_ action: () -> Void) {
        model.selection = BufferRef(serverID: server.id, bufferID: NetworkState.serverBufferID)
        action()
    }
}

/// A sidebar row: one window of one server, identified by both.
/// Only what the row shows, so rows don't carry (and compare) whole logs.
private struct SidebarItem: Identifiable, Equatable {
    let serverID: UUID
    let bufferID: String
    let name: String
    let kind: ChatBuffer.Kind
    let unreadCount: Int
    let highlightCount: Int
    let isJoined: Bool
    var id: BufferRef { BufferRef(serverID: serverID, bufferID: bufferID) }

    init(serverID: UUID, buffer: ChatBuffer) {
        self.serverID = serverID
        bufferID = buffer.id
        name = buffer.name
        kind = buffer.kind
        unreadCount = buffer.unreadCount
        highlightCount = buffer.highlightCount
        isJoined = buffer.isJoined
    }
}

/// Section header: server name with a status dot.
private struct ServerHeader: View {
    let server: ServerConnection
    let title: String

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(title)
        }
        .help(server.status)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(statusWord)")
    }

    private var statusWord: String {
        if server.isConnected { return "connected" }
        if server.isRunning { return "connecting" }
        return "not connected"
    }

    private var color: Color {
        if server.isConnected { return .green }
        if server.isRunning { return .orange }
        return .secondary.opacity(0.5)
    }
}

private struct BufferRow: View {
    let item: SidebarItem
    let isServerConnected: Bool
    /// `.increased` on the selected row of the focused sidebar, where the
    /// lime # would clash with the highlight; it follows the text there.
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        Label {
            Text(item.kind == .server ? "Server" : item.name)
                .foregroundStyle(isInactive ? .secondary : .primary)
                .fontWeight(item.highlightCount > 0 ? .semibold : .regular)
        } icon: {
            if item.kind == .channel {
                // A # in Citron's lime: what an IRC channel is, at a glance.
                Image(systemName: "number")
                    .fontWeight(.semibold)
                    .foregroundStyle(prominence == .increased
                        ? AnyShapeStyle(.primary)
                        : AnyShapeStyle(Color.citronLime.opacity(isInactive ? 0.45 : 1)))
            } else {
                Image(systemName: icon)
            }
        }
        .badge(item.unreadCount)
    }

    private var icon: String {
        switch item.kind {
        case .server: "server.rack"
        case .channel: "number"
        case .query: "person"
        }
    }

    private var isInactive: Bool {
        switch item.kind {
        case .server: !isServerConnected
        case .channel: !item.isJoined
        case .query: false
        }
    }
}

/// One-field sheet for Nickname…, Join Channel… and Topic… (LimeChat style).
private struct PromptView: View {
    let prompt: AppModel.Prompt
    let model: AppModel
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            TextField(placeholder, text: $text)
                .textFieldStyle(.roundedBorder)
                .frame(width: 320)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { model.prompt = nil }
                    .keyboardShortcut(.cancelAction)
                Button(actionTitle, action: commit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty && prompt != .topic)
            }
        }
        .padding(20)
        .onAppear {
            switch prompt {
            case .nickname: text = model.selectedServer?.state.nickname ?? ""
            case .topic: text = model.selectedBuffer?.topic ?? ""
            case .join: text = "#"
            }
        }
    }

    private var title: String {
        let server = model.selectedServer?.settings.displayName ?? ""
        switch prompt {
        case .nickname: return "Change Nickname on \(server)"
        case .join: return "Join Channel on \(server)"
        case .topic: return "Change Topic of \(model.selectedBuffer?.name ?? "")"
        }
    }

    private var placeholder: String {
        switch prompt {
        case .nickname: "New nickname"
        case .join: "#channel (several: #a,#b)"
        case .topic: "New topic"
        }
    }

    private var actionTitle: String {
        switch prompt {
        case .nickname: "Change"
        case .join: "Join"
        case .topic: "Set Topic"
        }
    }

    private func commit() {
        switch prompt {
        case .nickname: model.changeNickname(to: text)
        case .join: model.join(text)
        case .topic: model.setTopic(text)
        }
        model.prompt = nil
    }
}
