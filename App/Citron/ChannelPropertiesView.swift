import SessionKit
import SwiftUI

/// Channel → Add Channel… / Channel Properties… (⌘I), like LimeChat's.
struct ChannelPropertiesView: View {
    @State var editor: AppModel.ChannelEditor
    let onSave: (AppModel.ChannelEditor) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                Section {
                    if editor.isNew {
                        TextField("Channel", text: $editor.name, prompt: Text("#channel"))
                    } else {
                        LabeledContent("Channel", value: editor.name)
                    }
                    TextField("Password", text: $editor.key, prompt: Text("Only if the channel has one (+k)"))
                    Toggle("Join on connect", isOn: $editor.autoJoin)
                } footer: {
                    if !editor.autoJoin {
                        Text("The channel stays in the sidebar; right-click → Join when you want it.")
                    }
                }
                Section {
                    TextField("Modes", text: $editor.setup.modes, prompt: Text("+nt"))
                    TextField("Initial topic", text: $editor.setup.topic, prompt: Text("Optional"))
                } header: {
                    Text("When creating the channel")
                } footer: {
                    Text("Used only when you're the first one in, so the channel is new and you're its operator. Registered channels keep their own settings with ChanServ.")
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button(editor.isNew ? (editor.autoJoin ? "Add & Join" : "Add") : "Save") { onSave(editor) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!isValid)
            }
            .padding()
        }
        .frame(width: 420)
    }

    private var isValid: Bool {
        let name = editor.name.trimmingCharacters(in: .whitespaces)
        return name.count > 1 && !name.contains(" ") && !name.contains(",")
    }
}

/// Multi-line paste, or Edit → Paste Dialog… (⇧⌘V): check and edit the text
/// before it's sent, one line every half second.
struct PasteDialogView: View {
    @State var text: String
    let target: String
    let onSend: (String) -> Void
    let onCancel: () -> Void

    var body: some View {
        let count = AppModel.pasteLines(text).count
        VStack(alignment: .leading, spacing: 10) {
            Text("Paste to \(target)").font(.headline)
            TextEditor(text: $text)
                .font(.body.monospaced())
                .frame(minHeight: 180)
                .border(.separator)
            if count > 5 {
                Label("Many lines can look like flooding. Citron sends one line every half second.", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            HStack {
                Text(count == 1 ? "1 line" : "\(count) lines")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Send") { onSend(text) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(count == 0)
            }
        }
        .padding()
        .frame(width: 520)
    }
}
