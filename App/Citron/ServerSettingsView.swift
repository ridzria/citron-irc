import SwiftUI

/// Server → Add Server… / Server Properties… (LimeChat style).
struct ServerSettingsView: View {
    @State private var draft: ServerSettings
    @State private var serverPassword = ""
    @State private var nicknamePassword = ""
    /// Saved channels as typed ("#a #b"); parsed when saving.
    @State private var savedChannelsText: String
    private let isNew: Bool
    let onSave: (ServerSettings, _ serverPassword: String, _ nicknamePassword: String, _ connectNow: Bool) -> Void
    let onCancel: () -> Void

    init(
        editor: AppModel.Editor,
        onSave: @escaping (ServerSettings, String, String, Bool) -> Void,
        onCancel: @escaping () -> Void
    ) {
        _draft = State(initialValue: editor.settings)
        _savedChannelsText = State(initialValue: editor.settings.savedChannels.joined(separator: " "))
        isNew = editor.isNew
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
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
                }
                Section("You") {
                    TextField("Nickname", text: $draft.nickname, prompt: Text("Required"))
                    TextField("Real name", text: $draft.realname)
                    SecureField("Nickname password", text: $nicknamePassword, prompt: Text("Your NickServ password, if registered"))
                    Toggle("Log in with SASL when available", isOn: $draft.useSASL)
                }
                Section("On connect") {
                    TextField("Join channels", text: $draft.channels, prompt: Text("#channel #another"))
                    TextField("Other channels", text: $savedChannelsText, prompt: Text("Listed in the sidebar, not joined"))
                    Toggle("Connect when Citron starts", isOn: $draft.autoConnect)
                    Toggle("Save chat logs", isOn: $draft.saveLogs)
                }
            }
            .formStyle(.grouped)

            HStack {
                Text("Passwords are stored in your Keychain.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add" : "Save") { onSave(result, serverPassword, nicknamePassword, false) }
                    .disabled(!draft.isComplete)
                Button(isNew ? "Add & Connect" : "Save & Connect") { onSave(result, serverPassword, nicknamePassword, true) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!draft.isComplete)
            }
            .padding()
        }
        .frame(width: 460)
        .onAppear {
            serverPassword = Keychain.password(for: draft.serverPasswordKey) ?? ""
            nicknamePassword = Keychain.password(for: draft.nicknamePasswordKey) ?? ""
        }
    }

    /// The edited settings, with the "Other channels" text parsed.
    private var result: ServerSettings {
        var settings = draft
        settings.savedChannels = ServerSettings.parseChannels(savedChannelsText)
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
