import SessionKit
import SwiftUI

/// Channel → Mode… (⌘O): channel modes as checkboxes, like LimeChat.
/// Sends one MODE message with only what changed. Needs channel operator.
struct ChannelModeView: View {
    let channel: String
    let current: ChannelModes
    let onApply: (ChannelModes) -> Void
    let onCancel: () -> Void

    private static let flags: [(mode: Character, title: String)] = [
        ("s", "+s secret"),
        ("p", "+p private"),
        ("n", "+n no outside messages"),
        ("t", "+t topic set only by operators"),
        ("i", "+i invite only"),
        ("m", "+m moderated"),
    ]

    @State private var flags: Set<Character>
    @State private var hasKey: Bool
    @State private var key: String
    @State private var hasLimit: Bool
    @State private var limit: Int

    init(channel: String, current: ChannelModes, onApply: @escaping (ChannelModes) -> Void, onCancel: @escaping () -> Void) {
        self.channel = channel
        self.current = current
        self.onApply = onApply
        self.onCancel = onCancel
        _flags = State(initialValue: current.flags)
        _hasKey = State(initialValue: current.key != nil)
        _key = State(initialValue: current.key ?? "")
        _hasLimit = State(initialValue: current.limit != nil)
        _limit = State(initialValue: current.limit ?? 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                Section {
                    ForEach(Self.flags, id: \.mode) { item in
                        Toggle(item.title, isOn: binding(for: item.mode))
                    }
                } header: {
                    Text("Modes for \(channel)")
                }
                Section {
                    Toggle("+k password", isOn: $hasKey)
                    if hasKey {
                        TextField("Password", text: $key, prompt: Text("Channel password"))
                    }
                    Toggle("+l limit number of members", isOn: $hasLimit)
                    if hasLimit {
                        TextField("Members", value: $limit, format: .number.grouping(.never))
                    }
                } footer: {
                    Text("You need to be a channel operator (@) to change modes.")
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("OK") { onApply(desired) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(hasKey && key.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding()
        }
        .frame(width: 400)
    }

    private var desired: ChannelModes {
        // Keep modes the dialog doesn't show (e.g. +c, +r) as they are.
        let shown = Set(Self.flags.map(\.mode))
        let kept = current.flags.subtracting(shown)
        let trimmedKey = key.trimmingCharacters(in: .whitespaces)
        return ChannelModes(
            flags: kept.union(flags.intersection(shown)),
            key: hasKey && !trimmedKey.isEmpty ? trimmedKey : nil,
            limit: hasLimit && limit > 0 ? limit : nil
        )
    }

    private func binding(for mode: Character) -> Binding<Bool> {
        Binding(
            get: { flags.contains(mode) },
            set: { isOn in
                if isOn { flags.insert(mode) } else { flags.remove(mode) }
            }
        )
    }
}
