import SessionKit
import SwiftUI

/// Server → Add Server… / Server Properties… (LimeChat style, with tabs:
/// General, Details, On Login).
struct ServerSettingsView: View {
    /// One row of the On Login channel table.
    struct ChannelRow: Identifiable, Equatable {
        let id = UUID()
        var name: String
        var key: String
        /// Joined automatically on connect; otherwise only listed in the sidebar.
        var autoJoin: Bool
    }

    /// The four sections, picked with a segmented control.
    private enum Pane: String, CaseIterable, Identifiable {
        case general = "General", details = "Details", onLogin = "On Login", ignores = "Ignores"
        var id: Self { self }
    }

    @State private var pane: Pane = .general
    @State private var draft: ServerSettings
    @State private var serverPassword = ""
    @State private var nicknamePassword = ""
    @State private var proxyPassword = ""
    @State private var channels: [ChannelRow]
    @State private var selectedChannel: ChannelRow.ID?
    @State private var newIgnore = ""
    @State private var selectedIgnore: String?
    /// Alternative nicknames as typed ("a b c"); parsed when saving.
    @State private var alternateNicknamesText: String
    /// Login commands, one per line; parsed when saving.
    @State private var loginCommandsText: String
    private let isNew: Bool
    let onSave: (ServerSettings, _ serverPassword: String, _ nicknamePassword: String, _ connectNow: Bool) -> Void
    let onCancel: () -> Void

    init(
        editor: AppModel.Editor,
        onSave: @escaping (ServerSettings, String, String, Bool) -> Void,
        onCancel: @escaping () -> Void
    ) {
        let settings = editor.settings
        _draft = State(initialValue: settings)
        _channels = State(initialValue: Self.rows(from: settings))
        _alternateNicknamesText = State(initialValue: settings.alternateNicknames.joined(separator: " "))
        _loginCommandsText = State(initialValue: settings.loginCommands.joined(separator: "\n"))
        isNew = editor.isNew
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // A segmented control rather than a TabView: in a sheet on
            // macOS 27 the TabView's tabs collapsed into a tiny icon.
            Picker("Section", selection: $pane) {
                ForEach(Pane.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .frame(maxWidth: .infinity)
            .padding(.top)

            Group {
                switch pane {
                case .general: generalTab
                case .details: detailsTab
                case .onLogin: onLoginTab
                case .ignores: ignoresTab
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding([.horizontal, .top])

            HStack {
                Text("Passwords are stored in your Keychain.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add" : "Save") { save(connect: false) }
                    .disabled(!draft.isComplete)
                Button(isNew ? "Add & Connect" : "Save & Connect") { save(connect: true) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!draft.isComplete)
            }
            .padding()
        }
        .frame(width: 520, height: 600)
        .onAppear {
            serverPassword = Keychain.password(for: draft.serverPasswordKey) ?? ""
            nicknamePassword = Keychain.password(for: draft.nicknamePasswordKey) ?? ""
            proxyPassword = Keychain.password(for: draft.proxyPasswordKey) ?? ""
        }
    }

    // MARK: - General

    private var generalTab: some View {
        Form {
            if isNew {
                Section {
                    Picker("Network", selection: presetBinding) {
                        ForEach(ServerSettings.presets.indices, id: \.self) { index in
                            Text(ServerSettings.presets[index].name.isEmpty ? "Other…" : ServerSettings.presets[index].name)
                                .tag(index)
                        }
                    }
                }
            }
            Section("Server") {
                TextField("Name", text: $draft.name, prompt: Text("Shown in the sidebar"))
                TextField("Address", text: $draft.host, prompt: Text("irc.example.net"))
                TextField("Port", value: $draft.port, format: .number.grouping(.never))
                Toggle("Use secure connection (TLS)", isOn: $draft.useTLS)
                SecureField("Server password", text: $serverPassword, prompt: Text("Usually empty (bouncers use it)"))
                Toggle("Connect when Citron starts", isOn: $draft.autoConnect)
            }
            Section("You") {
                TextField("Nickname", text: $draft.nickname, prompt: Text("Required"))
                TextField("Alt. nicknames", text: $alternateNicknamesText, prompt: Text("Tried if your nickname is taken"))
                TextField("Login name", text: $draft.username, prompt: Text("Optional (ident)"))
                TextField("Real name", text: $draft.realname)
                SecureField("Nickname password", text: $nicknamePassword, prompt: Text("Your NickServ password, if registered"))
                Toggle("Log in with SASL when available", isOn: $draft.useSASL)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Details

    private var detailsTab: some View {
        Form {
            Section {
                TextField("Leaving comment", text: $draft.quitMessage, prompt: Text("Citron's default"))
            } footer: {
                Text("Shown to others when you disconnect.")
            }
            Section {
                Toggle("Save chat logs", isOn: $draft.saveLogs)
            }
            Section {
                Picker("Fallback encoding", selection: $draft.fallbackEncoding) {
                    ForEach(FallbackEncodings.choices, id: \.rawValue) { choice in
                        Text(choice.name).tag(choice.rawValue)
                    }
                }
            } header: {
                Text("Encoding")
            } footer: {
                Text("Citron uses UTF-8. Messages that aren't valid UTF-8 (from old clients) are read with this encoding.")
            }
            Section {
                Picker("Proxy", selection: $draft.proxyMode) {
                    Text("Use macOS settings").tag("system")
                    Text("None").tag("none")
                    Text("SOCKS 5").tag("socks5")
                }
                if draft.proxyMode == "socks5" {
                    TextField("Host", text: $draft.proxyHost, prompt: Text("proxy.example.net"))
                    TextField("Port", value: $draft.proxyPort, format: .number.grouping(.never))
                    TextField("Username", text: $draft.proxyUsername, prompt: Text("Optional"))
                    SecureField("Password", text: $proxyPassword, prompt: Text("Optional"))
                }
            } header: {
                Text("Proxy")
            } footer: {
                Text("\"Use macOS settings\" follows System Settings → Network → Details → Proxies.")
            }
            Section {
                Toggle("Accept invalid certificates", isOn: $draft.allowInvalidCertificates)
                    .disabled(!draft.useTLS)
            } header: {
                Text("Security")
            } footer: {
                Text("Only for private servers with a self-signed certificate. Leave off for public networks: it makes a fake server look trusted.")
            }
        }
        .formStyle(.grouped)
    }

    private func save(connect: Bool) {
        Keychain.setPassword(draft.proxyMode == "socks5" ? proxyPassword : nil, for: draft.proxyPasswordKey)
        onSave(result, serverPassword, nicknamePassword, connect)
    }

    // MARK: - On Login

    private var onLoginTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            Table($channels, selection: $selectedChannel) {
                TableColumn("Channel") { $row in
                    TextField("#channel", text: $row.name).labelsHidden()
                }
                TableColumn("Password") { $row in
                    TextField("", text: $row.key, prompt: Text("none")).labelsHidden()
                }
                .width(110)
                TableColumn("Join") { $row in
                    Toggle("", isOn: $row.autoJoin).labelsHidden()
                }
                .width(40)
            }
            .alternatingRowBackgrounds(.disabled)
            .frame(minHeight: 200)

            HStack(spacing: 4) {
                Button { addChannel() } label: {
                    Image(systemName: "plus").frame(width: 14, height: 14)
                }
                .help("Add a channel")
                .accessibilityLabel("Add Channel")
                Button { removeChannel() } label: {
                    Image(systemName: "minus").frame(width: 14, height: 14)
                }
                .disabled(selectedChannel == nil)
                .help("Remove the selected channel")
                .accessibilityLabel("Remove Channel")
                Spacer()
                Text("Unticked channels stay in the sidebar without joining.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("Perform commands on login (one per line):")
                .padding(.top, 8)
            TextEditor(text: $loginCommandsText)
                .font(.body.monospaced())
                .frame(height: 80)
                .border(.separator)
            Toggle("Set invisible (+i) mode on login", isOn: $draft.invisible)
        }
        .padding()
    }

    // MARK: - Ignores

    private var ignoresTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Messages, private messages, notices and CTCP from these people are hidden. Use a nickname, or a mask like nick!user@host with * and ? wildcards.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            List(selection: $selectedIgnore) {
                ForEach(draft.ignores, id: \.self) { mask in
                    Text(mask).tag(mask)
                }
            }
            .frame(minHeight: 200)
            .overlay {
                if draft.ignores.isEmpty {
                    Text("Nobody is ignored.").foregroundStyle(.secondary)
                }
            }
            HStack {
                TextField("nick or nick!user@host", text: $newIgnore)
                    .onSubmit(addIgnore)
                Button("Add", action: addIgnore)
                    .disabled(IgnoreMask.normalize(newIgnore).isEmpty)
                Button("Remove") {
                    draft.ignores.removeAll { $0 == selectedIgnore }
                    selectedIgnore = nil
                }
                .disabled(selectedIgnore == nil)
            }
            Text("Tip: type /ignore nick in any window, or right-click someone in the member list → Ignore.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
    }

    private func addIgnore() {
        let mask = IgnoreMask.normalize(newIgnore)
        guard !mask.isEmpty else { return }
        if !draft.ignores.contains(where: { $0.lowercased() == mask.lowercased() }) {
            draft.ignores.append(mask)
        }
        newIgnore = ""
    }

    private func addChannel() {
        let row = ChannelRow(name: "#", key: "", autoJoin: true)
        channels.append(row)
        selectedChannel = row.id
    }

    private func removeChannel() {
        channels.removeAll { $0.id == selectedChannel }
        selectedChannel = nil
    }

    // MARK: - Converting

    static func rows(from settings: ServerSettings) -> [ChannelRow] {
        var seen = Set<String>()
        var rows: [ChannelRow] = []
        func add(_ name: String, autoJoin: Bool) {
            guard seen.insert(IRCCase.fold(name)).inserted else { return }
            rows.append(ChannelRow(name: name, key: settings.channelKeys[IRCCase.fold(name)] ?? "", autoJoin: autoJoin))
        }
        settings.channelList.forEach { add($0, autoJoin: true) }
        settings.savedChannels.forEach { add($0, autoJoin: false) }
        return rows
    }

    /// The edited settings, with the channel table, alt. nicknames and login
    /// commands written back.
    private var result: ServerSettings {
        var settings = draft
        var joined: [String] = []
        var saved: [String] = []
        var keys: [String: String] = [:]
        var seen = Set<String>()
        for row in channels {
            guard let name = ServerSettings.parseChannels(row.name).first, name.count > 1,
                  seen.insert(IRCCase.fold(name)).inserted else { continue }
            if row.autoJoin { joined.append(name) } else { saved.append(name) }
            let key = row.key.trimmingCharacters(in: .whitespaces)
            if !key.isEmpty { keys[IRCCase.fold(name)] = key }
        }
        settings.channels = joined.joined(separator: " ")
        settings.savedChannels = saved
        settings.channelKeys = keys
        settings.alternateNicknames = alternateNicknamesText
            .split(whereSeparator: { $0 == " " || $0 == "," })
            .map(String.init)
        settings.loginCommands = loginCommandsText
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return settings
    }

    /// Picking a preset fills in name, address and port but keeps the nickname.
    private var presetBinding: Binding<Int> {
        Binding(
            get: {
                ServerSettings.presets.firstIndex { $0.host == draft.host && !$0.host.isEmpty } ?? ServerSettings.presets.count - 1
            },
            set: { index in
                let preset = ServerSettings.presets[index]
                draft.name = preset.name
                draft.host = preset.host
                draft.port = preset.port
                draft.useTLS = preset.useTLS
            }
        )
    }
}
