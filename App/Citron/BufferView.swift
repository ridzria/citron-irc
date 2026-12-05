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
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(buffer.lines) { line in
                            LineView(line: line)
                                .id(line.id)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .defaultScrollAnchor(.bottom)
                .onChange(of: buffer.lines.last?.id) { _, lastID in
                    if let lastID {
                        proxy.scrollTo(lastID, anchor: .bottom)
                    }
                }
            }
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
        Text(topic ?? "No topic")
            .font(.callout)
            .foregroundStyle(topic == nil ? .tertiary : .secondary)
            .lineLimit(2)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
    }
}

struct LineView: View {
    let line: ChatLine

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(line.date, format: .dateTime.hour().minute())
                .font(.caption.monospacedDigit())
                .foregroundStyle(.tertiary)
            content
                .textSelection(.enabled)
        }
        .padding(.vertical, 1)
        .padding(.horizontal, 4)
        .background(
            line.isHighlight ? Color.yellow.opacity(0.18) : Color.clear,
            in: RoundedRectangle(cornerRadius: 4)
        )
    }

    @ViewBuilder
    private var content: some View {
        let nick = line.nick ?? ""
        switch line.kind {
        case .message:
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(nick)
                    .fontWeight(.semibold)
                    .foregroundStyle(line.isSelf ? Color.accentColor : NickColor.color(for: nick))
                Text(line.text)
            }
        case .action:
            Text("• \(nick) \(line.text)")
                .italic()
                .foregroundStyle(NickColor.color(for: nick))
        case .notice:
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("-\(nick)-")
                    .fontWeight(.semibold)
                    .foregroundStyle(.orange)
                Text(line.text)
            }
        case .error:
            Text(line.text)
                .foregroundStyle(.red)
        case .join, .part, .quit, .kick, .nick, .topic, .mode, .info:
            Text(line.text)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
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
