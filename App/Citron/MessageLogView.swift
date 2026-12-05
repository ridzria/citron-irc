import AppKit
import IRCKit
import SessionKit
import SwiftUI

/// Asks the message log to open the find bar or jump to the next/previous match.
struct FindCommand: Equatable {
    let id: Int
    let action: NSTextFinder.Action
}

/// The message area: a read-only NSTextView, so you can select across many
/// lines, ⌘A / ⌘C, use the find bar (⌘F), and click links. Only new lines are
/// appended on update, so long logs stay fast. Scrolls to new messages only
/// when you're already at the bottom.
struct MessageLogView: NSViewRepresentable {
    /// Which buffer this is; its formatted text is kept between visits.
    let cacheKey: BufferRef
    let lines: [ChatLine]
    let findCommand: FindCommand?

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        // TextKit 1 stack on the buffer's cached storage. Non-contiguous layout
        // means only the visible part of a 5,000-line log is laid out.
        let log = MessageLogCache.log(for: cacheKey)
        let contentSize = scrollView.contentSize
        let layoutManager = NSLayoutManager()
        layoutManager.allowsNonContiguousLayout = true
        let container = NSTextContainer(containerSize: NSSize(width: contentSize.width, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layoutManager.addTextContainer(container)
        log.storage.addLayoutManager(layoutManager)

        let textView = MessageTextView(frame: NSRect(origin: .zero, size: contentSize), textContainer: container)
        textView.minSize = NSSize(width: 0, height: contentSize.height)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainerInset = NSSize(width: 10, height: 8)
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.isRichText = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticLinkDetectionEnabled = false
        textView.linkTextAttributes = [
            .foregroundColor: NSColor.linkColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .cursor: NSCursor.pointingHand,
        ]
        scrollView.documentView = textView

        context.coordinator.textView = textView
        context.coordinator.log = log
        context.coordinator.lastFindID = findCommand?.id
        context.coordinator.update(lines, forceScroll: true)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.update(lines, forceScroll: false)
        if let findCommand, findCommand.id != context.coordinator.lastFindID {
            context.coordinator.lastFindID = findCommand.id
            context.coordinator.perform(findCommand.action)
        }
    }

    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
        // Detach this view from the cached text so the cache doesn't keep it alive.
        if let layoutManager = coordinator.textView?.layoutManager {
            coordinator.log?.storage.removeLayoutManager(layoutManager)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    @MainActor
    final class Coordinator {
        weak var textView: MessageTextView?
        var log: MessageLog?
        var lastFindID: Int?

        func update(_ lines: [ChatLine], forceScroll: Bool) {
            guard let textView, let log else { return }
            let wasAtBottom = forceScroll || isAtBottom(textView)
            if !log.appendNewLines(lines) {
                log.rebuild(lines)
            }
            if wasAtBottom {
                textView.scrollToEndOfDocument(nil)
            }
        }

        func perform(_ action: NSTextFinder.Action) {
            guard let textView else { return }
            textView.window?.makeFirstResponder(textView)
            let item = NSMenuItem()
            item.tag = action.rawValue
            textView.performTextFinderAction(item)
        }

        private func isAtBottom(_ textView: NSTextView) -> Bool {
            guard let scrollView = textView.enclosingScrollView else { return true }
            let visible = scrollView.contentView.bounds
            return visible.maxY >= textView.bounds.height - 40
        }
    }
}

/// One buffer's formatted text, kept while Citron runs so switching back to a
/// busy channel doesn't re-format thousands of lines.
@MainActor
final class MessageLog {
    let storage = NSTextStorage()
    private var renderedIDs: [Int] = []
    private var lengths: [Int] = []

    /// Fast path: drop lines trimmed from the front, append new ones.
    /// Returns false if the lines changed some other way (clear, reconnect).
    func appendNewLines(_ lines: [ChatLine]) -> Bool {
        guard let lastRendered = renderedIDs.last, let firstID = lines.first?.id,
              let firstRendered = renderedIDs.first, firstID >= firstRendered,
              let lastIndex = lines.lastIndex(where: { $0.id == lastRendered }) else {
            return renderedIDs.isEmpty && lines.isEmpty
        }
        let removeCount = renderedIDs.prefix(while: { $0 < firstID }).count
        guard renderedIDs.count - removeCount == lastIndex + 1 else { return false }
        guard removeCount > 0 || lastIndex + 1 < lines.count else { return true }

        storage.beginEditing()
        if removeCount > 0 {
            let removedLength = lengths.prefix(removeCount).reduce(0, +)
            storage.deleteCharacters(in: NSRange(location: 0, length: removedLength))
            renderedIDs.removeFirst(removeCount)
            lengths.removeFirst(removeCount)
        }
        for line in lines[(lastIndex + 1)...] {
            let text = LineRenderer.render(line)
            storage.append(text)
            renderedIDs.append(line.id)
            lengths.append(text.length)
        }
        storage.endEditing()
        return true
    }

    func rebuild(_ lines: [ChatLine]) {
        let text = NSMutableAttributedString()
        renderedIDs = []
        lengths = []
        for line in lines {
            let rendered = LineRenderer.render(line)
            text.append(rendered)
            renderedIDs.append(line.id)
            lengths.append(rendered.length)
        }
        storage.setAttributedString(text)
    }
}

/// Formatted logs for every buffer that has been shown.
@MainActor
enum MessageLogCache {
    private static var logs: [BufferRef: MessageLog] = [:]

    static func log(for key: BufferRef) -> MessageLog {
        if let log = logs[key] { return log }
        let log = MessageLog()
        logs[key] = log
        return log
    }

    /// Forget a server's logs (its line numbers start again after a reset).
    static func removeLogs(forServer serverID: UUID) {
        logs = logs.filter { $0.key.serverID != serverID }
    }

    static func removeLog(for key: BufferRef) {
        logs[key] = nil
    }
}

/// The log's text view. Typing a normal key here sends it to the input box,
/// so clicking in the log never "eats" what you type.
final class MessageTextView: NSTextView {
    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if !flags.contains(.command), !flags.contains(.control),
           let characters = event.characters, !characters.isEmpty,
           characters.unicodeScalars.allSatisfy({ $0.value >= 0x20 && !(0xF700...0xF8FF).contains($0.value) }) {
            NotificationCenter.default.post(name: .citronTypeIntoInput, object: nil, userInfo: ["text": characters])
            return
        }
        super.keyDown(with: event)
    }
}

extension Notification.Name {
    /// Posted by the message log when the user types there; the input box takes over.
    static let citronTypeIntoInput = Notification.Name("CitronTypeIntoInput")
}

/// Turns a `ChatLine` into styled text for the log.
@MainActor
enum LineRenderer {
    private static let fontSize = NSFont.systemFontSize
    private static let baseFont = NSFont.systemFont(ofSize: fontSize)
    private static let timeFont = NSFont.monospacedDigitSystemFont(ofSize: fontSize - 1, weight: .regular)
    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
    private static let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// Wrapped lines line up after the time column.
    private static let paragraph: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.headIndent = ("00:00  " as NSString).size(withAttributes: [.font: timeFont]).width
        style.paragraphSpacing = 2
        return style
    }()

    static func render(_ line: ChatLine) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let base: [NSAttributedString.Key: Any] = [
            .font: baseFont,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph,
        ]

        result.append(NSAttributedString(
            string: timeFormatter.string(from: line.date) + "  ",
            attributes: base.merging([.font: timeFont, .foregroundColor: NSColor.tertiaryLabelColor]) { $1 }
        ))

        let nick = line.nick ?? ""
        let nickColor = line.isSelf ? NSColor.controlAccentColor : NSColor(NickColor.color(for: nick))
        switch line.kind {
        case .message:
            result.append(NSAttributedString(string: nick, attributes: base.merging([
                .font: NSFont.boldSystemFont(ofSize: fontSize), .foregroundColor: nickColor,
            ]) { $1 }))
            result.append(NSAttributedString(string: "  ", attributes: base))
            result.append(formatted(line.text, base: base))
        case .action:
            result.append(NSAttributedString(string: "• \(nick) ", attributes: base.merging([
                .font: italic(baseFont), .foregroundColor: nickColor,
            ]) { $1 }))
            result.append(formatted(line.text, base: base.merging([.font: italic(baseFont)]) { $1 }))
        case .notice:
            result.append(NSAttributedString(string: "-\(nick)- ", attributes: base.merging([
                .font: NSFont.boldSystemFont(ofSize: fontSize), .foregroundColor: NSColor.systemOrange,
            ]) { $1 }))
            result.append(formatted(line.text, base: base))
        case .error:
            result.append(formatted(line.text, base: base.merging([.foregroundColor: NSColor.systemRed]) { $1 }))
        case .join, .part, .quit, .kick, .nick, .topic, .mode, .info:
            result.append(formatted(line.text, base: base.merging([.foregroundColor: NSColor.secondaryLabelColor]) { $1 }))
        }

        // Links only in real messages: join/quit lines contain user@host,
        // which must not become email links (and skipping them is faster).
        switch line.kind {
        case .message, .action, .notice, .topic, .info, .error:
            addLinks(to: result)
        case .join, .part, .quit, .kick, .nick, .mode:
            break
        }
        if line.isHighlight {
            result.addAttribute(
                .backgroundColor,
                value: NSColor.systemYellow.withAlphaComponent(0.22),
                range: NSRange(location: 0, length: result.length)
            )
        }
        result.append(NSAttributedString(string: "\n", attributes: base))
        return result
    }

    /// Message text with mIRC bold/italic/underline/colours applied.
    private static func formatted(_ text: String, base: [NSAttributedString.Key: Any]) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let baseFont = base[.font] as? NSFont ?? self.baseFont
        let baseColor = base[.foregroundColor] as? NSColor ?? .labelColor
        for run in IRCFormatting.parse(text) {
            var attributes = base
            let style = run.style
            var font = style.monospace ? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular) : baseFont
            if style.bold { font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask) }
            if style.italic { font = italic(font) }
            attributes[.font] = font
            if style.underline { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
            if style.strikethrough { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            var foreground = style.foreground.flatMap(color) ?? baseColor
            var background = style.background.flatMap(color)
            if style.reverse {
                let swapped = background ?? NSColor.textBackgroundColor
                background = foreground
                foreground = swapped
            }
            attributes[.foregroundColor] = foreground
            if let background { attributes[.backgroundColor] = background }
            result.append(NSAttributedString(string: run.text, attributes: attributes))
        }
        return result
    }

    private static func addLinks(to text: NSMutableAttributedString) {
        guard let linkDetector else { return }
        let string = text.string
        for match in linkDetector.matches(in: string, range: NSRange(location: 0, length: (string as NSString).length)) {
            if let url = match.url {
                text.addAttribute(.link, value: url, range: match.range)
            }
        }
    }

    private static func italic(_ font: NSFont) -> NSFont {
        let descriptor = font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(.italic))
        return NSFont(descriptor: descriptor, size: font.pointSize) ?? font
    }

    /// The classic 16 mIRC colours; others fall back to the default colour.
    private static func color(_ color: IRCColor) -> NSColor? {
        switch color {
        case .rgb(let value):
            return NSColor(
                srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
                green: CGFloat((value >> 8) & 0xFF) / 255,
                blue: CGFloat(value & 0xFF) / 255,
                alpha: 1
            )
        case .palette(let number):
            guard number >= 0, number < palette.count else { return nil }
            let (red, green, blue) = palette[number]
            return NSColor(srgbRed: red / 255, green: green / 255, blue: blue / 255, alpha: 1)
        }
    }

    private static let palette: [(CGFloat, CGFloat, CGFloat)] = [
        (255, 255, 255), (0, 0, 0), (0, 0, 127), (0, 147, 0),
        (255, 0, 0), (127, 0, 0), (156, 0, 156), (252, 127, 0),
        (255, 255, 0), (0, 252, 0), (0, 147, 147), (0, 255, 255),
        (0, 0, 252), (255, 0, 255), (127, 127, 127), (210, 210, 210),
    ]
}

/// Plain topic text for the topic bar (formatting codes removed).
enum IRCTextStripper {
    static func strip(_ text: String) -> String {
        IRCFormatting.strip(text)
    }
}
