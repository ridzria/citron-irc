import AppKit
import IRCKit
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
    /// Text just brought back with ↑/↓. While it's unchanged the command
    /// helper stays hidden, so ↑/↓ keep moving through history even when the
    /// recalled line is a command like "/clear".
    @State private var recalledText: String?
    /// The colour palette above the message box (Ctrl+K or the colour button).
    @State private var showPalette = false
    /// Settings → Appearance → "Show formatting buttons".
    @AppStorage(FormattingButtons.settingKey) private var showFormattingButtons = true

    var body: some View {
        VStack(spacing: 0) {
            // Inside the conversation (not a safe-area inset), so it sits
            // below the title like the topic bar does.
            if model.showNotificationsBlockedBar {
                NotificationsBlockedBar {
                    model.openNotificationSettings()
                } onDismiss: {
                    model.dismissNotificationsBar()
                }
                Divider()
            }
            if Updater.shared.showsOldBuildReminder {
                OldBuildBar {
                    Updater.shared.checkForUpdates()
                } onDismiss: {
                    Updater.shared.snoozeOldBuildReminder()
                }
                Divider()
            }
            if buffer.kind == .channel {
                TopicBar(topic: buffer.topic, style: appearance.style) { channel in
                    model.servers.first { $0.id == ref.serverID }?.joinAndShow(channel)
                }
                Divider()
            }
            MessageLogView(
                cacheKey: ref,
                lines: visibleLines,
                findCommand: model.findCommand,
                style: appearance.style,
                markAfterID: model.marks[ref],
                markJumpID: model.markJumpID,
                onNickAction: { action, nick in model.memberAction(action, nick: nick, in: ref) },
                isIgnored: { nick in model.servers.first { $0.id == ref.serverID }?.isIgnored(nick) ?? false },
                onChannel: { channel in model.servers.first { $0.id == ref.serverID }?.joinAndShow(channel) }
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
                .overlay(alignment: .bottomTrailing) {
                    if showPalette {
                        ColorPalette { showPalette = false }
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
                        let value = up ? model.historyPrevious(current: current) : model.historyNext()
                        if let value { recalledText = value }
                        return value
                    },
                    onComplete: { current in model.complete(current) },
                    onEdit: { model.inputChanged() },
                    onSpecialKey: handleSpecialKey,
                    textColor: appearance.style.background == nil ? nil : appearance.style.text,
                    font: appearance.style.background == nil ? nil : appearance.style.font,
                    onMultilinePaste: { text in model.pasteText = text }
                )
                if showFormattingButtons, buffer.kind != .server {
                    FormattingButtons(showPalette: $showPalette)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(themeBackground)
        }
        .onChange(of: input) { _, newValue in
            commandSelection = 0
            helperDismissed = false
            if newValue != recalledText { recalledText = nil }
            // Typing a colour number after Ctrl+K keeps the palette; anything else closes it.
            if showPalette, newValue.range(of: "\u{03}[0-9]{0,2}(,[0-9]{0,2})?$", options: .regularExpression) == nil {
                showPalette = false
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .citronShowColorPalette)) { _ in
            if buffer.kind != .server { showPalette = true }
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
        return buffer.lines.filter {
            $0.kind != .join && $0.kind != .part && $0.kind != .quit && !Self.isServerModeLine($0)
        }
    }

    /// "cadmium.libera.chat sets mode +Cnst": modes the server sets by itself
    /// (when a channel is created). Nicknames can't contain a dot, so a dot in
    /// the first word means a server. Hidden together with joins and parts.
    static func isServerModeLine(_ line: ChatLine) -> Bool {
        guard line.kind == .mode, let who = line.text.split(separator: " ").first else { return false }
        return who.contains(".")
    }

    // MARK: - Command helper

    /// "/jo" → matching commands, while the first word is still being typed.
    private var visibleMatches: [CommandInfo] {
        guard !helperDismissed, input != recalledText,
              input.hasPrefix("/"), !input.hasPrefix("//"), !input.contains(" ") else { return [] }
        return Array(CommandCatalog.matches(String(input.dropFirst())).prefix(8))
    }

    /// "/kick " → the usage line for /kick.
    private var usageHint: CommandInfo? {
        guard input.hasPrefix("/"), !input.hasPrefix("//"), let space = input.firstIndex(of: " ") else { return nil }
        return CommandCatalog.info(for: String(input[input.index(after: input.startIndex)..<space]))
    }

    private func handleSpecialKey(_ key: InputSpecialKey, _ current: String) -> InputKeyResult {
        if showPalette, key == .escape {
            showPalette = false
            return .handled
        }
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
                .foregroundStyle(.secondary)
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
    /// Clicking a #channel in the topic joins it, like in the chat.
    var onChannel: (String) -> Void = { _ in }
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
                .accessibilityLabel(isExpanded ? "Show less of the topic" : "Show the whole topic")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(style.background.map { Color(nsColor: $0) } ?? .clear)
        .environment(\.openURL, OpenURLAction { url in
            if let channel = Self.channelName(from: url) {
                onChannel(channel)
                return .handled
            }
            return .systemAction
        })
    }

    private func topicText(_ plain: String?, lineLimit: Int?) -> some View {
        // Each piece carries its own colour: a view-wide foregroundStyle would
        // paint over the topic's mIRC colours.
        Text(topic.map { Self.formatted($0, color: Color(nsColor: style.events), background: style.background, link: Color(nsColor: style.link)) } ?? Self.noTopic(style))
            .font(.callout)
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

    /// The topic with its mIRC bold/italic/underline/colours, and clickable links.
    private static func noTopic(_ style: RenderStyle) -> AttributedString {
        var text = AttributedString("No topic")
        text.foregroundColor = Color(nsColor: style.timestamp)
        return text
    }

    private static let channelScheme = "citron-channel"

    private static func channelURL(_ name: String) -> URL? {
        var components = URLComponents()
        components.scheme = channelScheme
        components.path = name
        return components.url
    }

    private static func channelName(from url: URL) -> String? {
        guard url.scheme == channelScheme,
              let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.path, !path.isEmpty else { return nil }
        return path
    }

    static func formatted(_ raw: String, color defaultColor: Color, background barBackground: NSColor? = nil, link linkColor: Color? = nil) -> AttributedString {
        var result = AttributedString()
        for run in IRCFormatting.parse(raw) {
            var piece = AttributedString(run.text)
            let runStyle = run.style
            if runStyle.bold && runStyle.italic {
                piece.font = .callout.bold().italic()
            } else if runStyle.bold {
                piece.font = .callout.bold()
            } else if runStyle.italic {
                piece.font = .callout.italic()
            } else if runStyle.monospace {
                piece.font = .callout.monospaced()
            }
            if runStyle.underline { piece.underlineStyle = .single }
            if runStyle.strikethrough { piece.strikethroughStyle = .single }
            var foreground = LineRenderer.readableForeground(runStyle, on: barBackground)
            var background = runStyle.background.flatMap(LineRenderer.color)
            if runStyle.reverse {
                swap(&foreground, &background)
            }
            piece.foregroundColor = foreground.map { Color(nsColor: $0) } ?? defaultColor
            if let background { piece.backgroundColor = Color(nsColor: background) }
            result += piece
        }
        let text = String(result.characters)
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return result
        }
        let whole = NSRange(location: 0, length: (text as NSString).length)
        // Same characters in `text` and `result`: map by character offset.
        func mark(_ nsRange: NSRange, as url: URL) {
            guard let range = Range(nsRange, in: text) else { return }
            let start = text.distance(from: text.startIndex, to: range.lowerBound)
            let count = text.distance(from: range.lowerBound, to: range.upperBound)
            let lower = result.characters.index(result.characters.startIndex, offsetBy: start)
            let upper = result.characters.index(lower, offsetBy: count)
            // Look like links, as in the chat: link colour, underlined.
            result[lower..<upper].link = url
            result[lower..<upper].underlineStyle = .single
            if let linkColor { result[lower..<upper].foregroundColor = linkColor }
        }
        var linked: [NSRange] = []
        for match in detector.matches(in: text, range: whole) {
            guard let url = match.url, let range = Range(match.range, in: text),
                  LinkRules.shouldLink(String(text[range])) else { continue }
            mark(match.range, as: url)
            linked.append(match.range)
        }
        // #channels join when clicked (skipping any inside a web link).
        for match in LineRenderer.channelPattern?.matches(in: text, range: whole) ?? [] {
            guard !linked.contains(where: { NSIntersectionRange($0, match.range).length > 0 }),
                  let url = channelURL((text as NSString).substring(with: match.range)) else { continue }
            mark(match.range, as: url)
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
