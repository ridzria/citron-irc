import SwiftUI
import SessionKit

/// One conversation: topic, messages and the input box.
struct BufferView: View {
    let buffer: ChatBuffer
    let nickname: String
    let model: AppModel

    @State private var input = ""

    var body: some View {
        VStack(spacing: 0) {
            if buffer.kind == .channel {
                TopicBar(topic: buffer.topic)
                Divider()
            }
            MessageLogView(lines: buffer.lines, findCommand: model.findCommand)
            Divider()
            HStack(spacing: 8) {
                Text(nickname)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
                ChatInputField(
                    text: $input,
                    placeholder: placeholder,
                    onSubmit: {
                        model.submit(input)
                        input = ""
                    },
                    onHistory: { up, current in
                        up ? model.historyPrevious(current: current) : model.historyNext()
                    },
                    onComplete: { current in model.complete(current) },
                    onEdit: { model.inputChanged() }
                )
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }

    private var placeholder: String {
        switch buffer.kind {
        case .server: "Type a command, e.g. /join #channel"
        case .channel: "Message \(buffer.name)"
        case .query: "Message \(buffer.name)"
        }
    }
}

private struct TopicBar: View {
    let topic: String?

    var body: some View {
        Text(topic.map(IRCTextStripper.strip) ?? "No topic")
            .font(.callout)
            .foregroundStyle(topic == nil ? .tertiary : .secondary)
            .lineLimit(2)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
    }
}

/// Stable per-nickname colours (same nick → same colour on every launch).
enum NickColor {
    private static let palette: [Color] = [
        .blue, .green, .orange, .pink, .purple, .teal, .indigo, .mint, .cyan, .brown,
    ]

    static func color(for nick: String) -> Color {
        var hash: UInt32 = 5381
        for byte in IRCCase.fold(nick).utf8 {
            hash = (hash &* 33) &+ UInt32(byte)
        }
        return palette[Int(hash % UInt32(palette.count))]
    }
}
