import SwiftUI

/// Edit the server and nickname. Shown on first launch and from the toolbar.
struct ServerSettingsView: View {
    @State private var draft: ServerSettings
    let onSave: (ServerSettings, _ connectNow: Bool) -> Void
    let onCancel: () -> Void

    init(
        settings: ServerSettings,
        onSave: @escaping (ServerSettings, Bool) -> Void,
        onCancel: @escaping () -> Void
    ) {
        _draft = State(initialValue: settings)
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                Section("Server") {
                    TextField("Address", text: $draft.host, prompt: Text("irc.libera.chat"))
                    TextField("Port", value: $draft.port, format: .number.grouping(.never))
                    Toggle("Use secure connection (TLS)", isOn: $draft.useTLS)
                }
                Section("You") {
                    TextField("Nickname", text: $draft.nickname, prompt: Text("Required"))
                    TextField("Real name", text: $draft.realname)
                }
                Section("Channels") {
                    TextField("Join on connect", text: $draft.channels, prompt: Text("#citron-test #swift"))
                }
            }
            .formStyle(.grouped)

            HStack {
                Text("Passwords and SASL login are coming soon.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Save") { onSave(draft, false) }
                    .disabled(!draft.isComplete)
                Button("Save & Connect") { onSave(draft, true) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!draft.isComplete)
            }
            .padding()
        }
        .frame(width: 440)
    }
}
