import AppKit
import SwiftUI
import SessionKit

/// One conversation: topic, messages and the input box.
struct BufferView: View {
    let ref: BufferRef
    let buffer: ChatBuffer
    let nickname: String
    let model: AppModel

    @State private var input = ""
    /// Highlighted row in the command helper.
    @State private var commandSelection = 0
    /// Esc hides the helper until the text changes.
    @State private var helperDismissed = false

    var body: some View {
        VStack(spacing: 0) {
            if buffer.kind == .channel {
                TopicBar(topic: buffer.topic, style: appearance.style)
                Divider()
            }
            MessageLogView(
                cacheKey: ref,
                lines: visibleLines,
                findCommand: model.findCommand,
                style: appearance.style,
                markAfterID: model.marks[ref],
                markJumpID: model.markJumpID
            )
                .overlay(alignment: .bottomLeading) {
                    if !visibleMatches.isEmpty {
                        CommandHelper(
                            commands: visibleMatches,
                            selection: min(commandSelection, visibleMatches.count - 1)
                        ) { command in
                            input = "/\(command.name) "
                        }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 6)
                    } else if let usage = usageHint {
                        UsageHint(command: usage)
                            .padding(.horizontal, 10)
                            .padding(.bottom, 6)
                    }
                }
            Divider()
            HStack(spacing: 8) {
                Text(nickname)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Color(nsColor: appearance.style.ownNick))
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
                    onEdit: { model.inputChanged() },
                    onSpecialKey: handleSpecialKey,
                    textColor: appearance.style.background == nil ? nil : appearance.style.text,
                    font: appearance.style.background == nil ? nil : appearance.style.font,
                    onMultilinePaste: buffer.kind == .server ? nil : { text in model.pasteText = text }
                )
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(themeBackground)
        }
        .onChange(of: input) { _, _ in
            commandSelection = 0
            helperDismissed = false
        }
    }

    private var appearance: AppearanceStore { AppearanceStore.shared }

    /// Theme background for the topic bar and input box (none for the system theme).
    private var themeBackground: Color {
        appearance.style.background.map { Color(nsColor: $0) } ?? .clear
    }

    /// Settings → Appearance → "Show joins, parts and quits".
    private var visibleLines: [ChatLine] {
        guard !appearance.showJoinsParts else { return buffer.lines }
        return buffer.lines.filter { $0.kind != .join && $0.kind != .part && $0.kind != .quit }
    }

    // MARK: - Command helper

    /// "/jo" → matching commands, while the first word is still being typed.
    private var visibleMatches: [CommandInfo] {
        guard !helperDismissed, input.hasPrefix("/"), !input.hasPrefix("//"), !input.contains(" ") else { return [] }
        return Array(CommandCatalog.matches(String(input.dropFirst())).prefix(8))
    }

    /// "/kick " → the usage line for /kick.
    private var usageHint: CommandInfo? {
        guard input.hasPrefix("/"), !input.hasPrefix("//"), let space = input.firstIndex(of: " ") else { return nil }
        return CommandCatalog.info(for: String(input[input.index(after: input.startIndex)..<space]))
    }

    private func handleSpecialKey(_ key: InputSpecialKey, _ current: String) -> InputKeyResult {
        let matches = visibleMatches
        guard !matches.isEmpty else { return .notHandled }
        let selected = min(commandSelection, matches.count - 1)
        switch key {
        case .up:
            commandSelection = max(0, selected - 1)
            return .handled
        case .down:
            commandSelection = min(matches.count - 1, selected + 1)
            return .handled
        case .tab:
            return .replace("/\(matches[selected].name) ")
        case .enter:
            // A complete command name (e.g. "/clear") runs; a partial one completes.
            let typed = String(current.dropFirst()).lowercased()
            if CommandCatalog.info(for: typed) != nil { return .notHandled }
            return .replace("/\(matches[selected].name) ")
        case .escape:
            helperDismissed = true
            return .handled
        }
    }

    private var placeholder: String {
        switch buffer.kind {
        case .server: "Type a command, e.g. /join #channel  (type / to see all)"
        case .channel: "Message \(buffer.name)"
        case .query: "Message \(buffer.name)"
        }
    }
}

/// The popup above the input box while typing "/…" (like web.libera.chat).
private struct CommandHelper: View {
    let commands: [CommandInfo]
    let selection: Int
    let onPick: (CommandInfo) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(commands.enumerated()), id: \.element.id) { index, command in
                Button { onPick(command) } label: {
                    HStack(spacing: 12) {
                        Text("/\(command.name)")
                            .font(.body.monospaced().weight(.semibold))
                            .frame(width: 96, alignment: .leading)
                        Text(command.summary)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
                    .background(index == selection ? Color.accentColor.opacity(0.25) : Color.clear)
                }
                .buttonStyle(.plain)
            }
            Text("↑↓ choose · Tab or Return to pick · Esc to hide")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
        }
        .frame(maxWidth: 460, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
        .shadow(radius: 6, y: 2)
    }
}

/// One line above the input box showing how to use the command being typed.
private struct UsageHint: View {
    let command: CommandInfo

    var body: some View {
        HStack(spacing: 8) {
            Text(command.usage)
                .font(.callout.monospaced())
            Text("— \(command.summary)")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
    }
}

private struct TopicBar: View {
    let topic: String?
    let style: RenderStyle
    @State private var isExpanded = false
    /// Height of the whole topic, measured so the expanded bar fits it.
    @State private var fullHeight: CGFloat = 0

    var body: some View {
        let plain = topic.map(IRCTextStripper.strip)
        HStack(alignment: .top, spacing: 6) {
            if isExpanded {
                // Long topics scroll inside the bar, so the window never grows.
                ScrollView(.vertical) {
                    topicText(plain, lineLimit: nil)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
                }
                .frame(height: min(max(fullHeight, 20), 120))
            } else {
                topicText(plain, lineLimit: 2)
            }
            if let plain, plain.count > 80 {
                Button {
                    isExpanded.toggle()
                } label: {
                    // Theme colour: the bar can be light while macOS is dark, and the
                    // default (white) symbol would be invisible.
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .foregroundStyle(Color(nsColor: style.events))
                }
                .buttonStyle(.borderless)
                .fixedSize()
                .help(isExpanded ? "Show less" : "Show the whole topic")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(style.background.map { Color(nsColor: $0) } ?? .clear)
    }

    private func topicText(_ plain: String?, lineLimit: Int?) -> some View {
        Text(plain.map(Self.linked) ?? AttributedString("No topic"))
            .font(.callout)
            .foregroundStyle(Color(nsColor: topic == nil ? style.timestamp : style.events))
            .lineLimit(lineLimit)
            // Selectable text ignores lineLimit on macOS and overflows the
            // bar, so the topic is copied from the right-click menu instead.
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .help(plain ?? "")
            .contextMenu {
                if let plain {
                    Button("Copy Topic") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(plain, forType: .string)
                    }
                }
            }
    }

    /// The topic with web links made clickable.
    static func linked(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return result
        }
        let matches = detector.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
        for match in matches {
            guard let url = match.url,
                  let range = Range(match.range, in: text),
                  let lower = AttributedString.Index(range.lowerBound, within: result),
                  let upper = AttributedString.Index(range.upperBound, within: result) else { continue }
            result[lower..<upper].link = url
        }
        return result
    }
}

/// Stable per-nickname colours (same nick → same colour on every launch).
enum NickColor {
    private static let palette: [Color] = [
        .blue, .green, .orange, .pink, .purple, .teal, .indigo, .mint, .cyan, .brown,
    ]

    static func color(for nick: String) -> Color {
        palette[index(for: nick, count: palette.count)]
    }

    /// Stable position of a nickname in a palette of `count` colours.
    static func index(for nick: String, count: Int) -> Int {
        var hash: UInt32 = 5381
        for byte in IRCCase.fold(nick).utf8 {
            hash = (hash &* 33) &+ UInt32(byte)
        }
        return Int(hash % UInt32(max(count, 1)))
    }
}
