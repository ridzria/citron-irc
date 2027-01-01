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
    /// Theme and appearance settings (Settings → Appearance).
    let style: RenderStyle
    /// View → Mark Scrollback: draw a line after this line ID.
    var markAfterID: Int? = nil
    /// Changes when View → Go To Mark is chosen.
    var markJumpID = 0
    /// Clicking a nickname in the messages: its menu (same as the member list).
    var onNickAction: ((MemberAction, String) -> Void)? = nil
    var isIgnored: ((String) -> Bool)? = nil
    /// Clicking a #channel in the messages.
    var onChannel: ((String) -> Void)? = nil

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
        let layoutManager = DividerLayoutManager()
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
        scrollView.documentView = textView

        context.coordinator.textView = textView
        context.coordinator.log = log
        textView.onNickAction = onNickAction
        textView.isIgnored = isIgnored
        textView.onChannel = onChannel
        context.coordinator.lastFindID = findCommand?.id
        context.coordinator.lastMarkJumpID = markJumpID
        context.coordinator.update(lines, style: style, mark: markAfterID, forceScroll: false)
        // Back where you were: at the newest line, or where you'd scrolled up
        // to. Done after the first layout pass — scrolling now, before the
        // view has its size, would leave it at the top.
        context.coordinator.restorePosition()
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        if let textView = context.coordinator.textView {
            textView.onNickAction = onNickAction
            textView.isIgnored = isIgnored
            textView.onChannel = onChannel
        }
        context.coordinator.update(lines, style: style, mark: markAfterID, forceScroll: false)
        if let findCommand, findCommand.id != context.coordinator.lastFindID {
            context.coordinator.lastFindID = findCommand.id
            context.coordinator.perform(findCommand.action)
        }
        if markJumpID != context.coordinator.lastMarkJumpID {
            context.coordinator.lastMarkJumpID = markJumpID
            context.coordinator.scrollToMark()
        }
    }

    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
        // Remember where you were for the next visit.
        coordinator.rememberPosition()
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
        var lastMarkJumpID = 0

        func update(_ lines: [ChatLine], style: RenderStyle, mark: Int?, forceScroll: Bool) {
            guard let textView, let log else { return }
            let wasAtBottom = forceScroll || isAtBottom(textView)
            if appliedStyleVersion != style.version {
                appliedStyleVersion = style.version
                apply(style, to: textView)
            }
            let markChanged = log.markAfterID != mark
            log.markAfterID = mark
            if markChanged || log.styleVersion != style.version || !log.appendNewLines(lines, style: style) {
                log.rebuild(lines, style: style)
            }
            if wasAtBottom {
                textView.scrollToEndOfDocument(nil)
            }
        }

        private var appliedStyleVersion: Int?

        /// Background and link colours of the view itself.
        private func apply(_ style: RenderStyle, to textView: NSTextView) {
            let scrollView = textView.enclosingScrollView
            if let background = style.background {
                textView.drawsBackground = true
                textView.backgroundColor = background
                scrollView?.drawsBackground = true
                scrollView?.backgroundColor = background
            } else {
                textView.drawsBackground = false
                scrollView?.drawsBackground = false
            }
            textView.linkTextAttributes = [
                .foregroundColor: style.link,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .cursor: NSCursor.pointingHand,
            ]
            textView.selectedTextAttributes = [.backgroundColor: NSColor.selectedTextBackgroundColor]
        }

        /// View → Go To Mark: scroll to the mark line and flash it.
        func scrollToMark() {
            guard let textView, let range = log?.markRange() else { return }
            textView.scrollRangeToVisible(range)
            textView.showFindIndicator(for: range)
        }

        func perform(_ action: NSTextFinder.Action) {
            guard let textView else { return }
            textView.window?.makeFirstResponder(textView)
            let item = NSMenuItem()
            item.tag = action.rawValue
            textView.performTextFinderAction(item)
        }

        /// Leaving this conversation: at the bottom → come back to the newest
        /// line; scrolled up → come back to the same place.
        func rememberPosition() {
            guard let textView, let log else { return }
            guard !isAtBottom(textView),
                  let layoutManager = textView.layoutManager,
                  let container = textView.textContainer else {
                log.savedTopCharacter = nil
                return
            }
            let visible = textView.visibleRect
            let point = NSPoint(x: textView.textContainerInset.width, y: visible.minY - textView.textContainerInset.height)
            let glyph = layoutManager.glyphIndex(for: point, in: container)
            log.savedTopCharacter = layoutManager.characterIndexForGlyph(at: glyph)
        }

        /// Coming back to this conversation (see `rememberPosition`).
        func restorePosition() {
            Task { @MainActor [weak self] in
                guard let self, let textView = self.textView, let log = self.log else { return }
                let length = log.storage.length
                if let top = log.savedTopCharacter, top < length,
                   let layoutManager = textView.layoutManager,
                   let container = textView.textContainer {
                    let glyphs = layoutManager.glyphRange(forCharacterRange: NSRange(location: top, length: 0), actualCharacterRange: nil)
                    layoutManager.ensureLayout(forGlyphRange: NSRange(location: 0, length: glyphs.location))
                    let rect = layoutManager.boundingRect(forGlyphRange: NSRange(location: glyphs.location, length: 1), in: container)
                    textView.scroll(NSPoint(x: 0, y: rect.minY + textView.textContainerInset.height))
                } else {
                    textView.scrollToEndOfDocument(nil)
                }
            }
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
    /// The RenderStyle version the text was formatted with.
    private(set) var styleVersion = -1
    private var renderedIDs: [Int] = []
    private var lengths: [Int] = []
    /// View → Mark Scrollback: the mark is drawn after this line. Set before
    /// `rebuild` (changing it needs a rebuild).
    var markAfterID: Int?
    /// Where you'd scrolled up to when you left this conversation (the first
    /// visible character); nil = you were at the newest line.
    var savedTopCharacter: Int?
    private var markerLength = 0

    /// Where the mark line is in the text, if it's still in the log.
    func markRange() -> NSRange? {
        guard let id = markAfterID, let index = renderedIDs.firstIndex(of: id), markerLength > 0 else { return nil }
        let end = lengths[0...index].reduce(0, +)
        return NSRange(location: end - markerLength, length: markerLength - 1)
    }

    /// A line plus, if it's the marked one, the mark under it.
    private func renderWithMark(_ line: ChatLine, style: RenderStyle) -> NSAttributedString {
        let text = LineRenderer.render(line, style: style)
        guard line.id == markAfterID else { return text }
        let marker = LineRenderer.marker(style: style)
        markerLength = marker.length
        let combined = NSMutableAttributedString(attributedString: text)
        combined.append(marker)
        return combined
    }

    /// Fast path: drop lines trimmed from the front, append new ones.
    /// Returns false if the lines changed some other way (clear, reconnect).
    func appendNewLines(_ lines: [ChatLine], style: RenderStyle) -> Bool {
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
            let text = renderWithMark(line, style: style)
            storage.append(text)
            renderedIDs.append(line.id)
            lengths.append(text.length)
        }
        storage.endEditing()
        return true
    }

    func rebuild(_ lines: [ChatLine], style: RenderStyle) {
        let text = NSMutableAttributedString()
        styleVersion = style.version
        renderedIDs = []
        lengths = []
        for line in lines {
            let rendered = renderWithMark(line, style: style)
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
/// Draws the full-width rule of date lines: a hairline from the left edge to
/// just before the text and from just after it to the right edge. Drawn at
/// display time, so it follows the window width.
final class DividerLayoutManager: NSLayoutManager {
    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard let storage = textStorage, storage.length > 0 else { return }
        let characters = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        let whole = NSRange(location: 0, length: storage.length)
        var location = characters.location
        while location < NSMaxRange(characters) {
            var range = NSRange()
            let value = storage.attribute(.citronDivider, at: location, longestEffectiveRange: &range, in: whole)
            defer { location = max(NSMaxRange(range), location + 1) }
            guard let color = value as? NSColor else { continue }
            let glyphs = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            guard glyphs.length > 0, let container = textContainer(forGlyphAt: glyphs.location, effectiveRange: nil) else { continue }
            let fragment = lineFragmentRect(forGlyphAt: glyphs.location, effectiveRange: nil)
            let text = boundingRect(forGlyphRange: glyphs, in: container)
            let gap: CGFloat = 8
            let left = fragment.minX + container.lineFragmentPadding
            let right = fragment.maxX - container.lineFragmentPadding
            // Through the middle of the lowercase letters: baseline minus half the x-height.
            let font = storage.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont
            let baseline = fragment.minY + self.location(forGlyphAt: glyphs.location).y
            let y = (baseline - (font?.xHeight ?? 6) / 2 + origin.y).rounded(.down)
            color.setFill()
            let leftWidth = text.minX - gap - left
            if leftWidth > 0 {
                NSRect(x: left + origin.x, y: y, width: leftWidth, height: 1).fill(using: .sourceOver)
            }
            let rightStart = text.maxX + gap
            if right - rightStart > 0 {
                NSRect(x: rightStart + origin.x, y: y, width: right - rightStart, height: 1).fill(using: .sourceOver)
            }
        }
    }
}

final class MessageTextView: NSTextView {
    var onNickAction: ((MemberAction, String) -> Void)?
    var isIgnored: ((String) -> Bool)?
    var onChannel: ((String) -> Void)?
    private var menuNick: String?
    private var handTrackingArea: NSTrackingArea?

    /// A single click on a nickname opens its menu; on a #channel joins it.
    /// Anything else (selecting, links) works as usual.
    override func mouseDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard event.clickCount == 1, flags.isEmpty, let storage = textStorage,
              let index = clickedCharacter(event), index < storage.length else {
            super.mouseDown(with: event)
            return
        }
        if let nick = storage.attribute(.citronNick, at: index, effectiveRange: nil) as? String, onNickAction != nil {
            showMenu(for: nick, event: event)
            return
        }
        if let channel = storage.attribute(.citronChannel, at: index, effectiveRange: nil) as? String, let onChannel {
            onChannel(channel)
            return
        }
        super.mouseDown(with: event)
    }

    // Links, nicknames and #channels show the pointing hand. The `.cursor`
    // attribute alone doesn't do it reliably in this scroll view (cursor
    // rects aren't rebuilt as lines arrive), so set it on every mouse move.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if handTrackingArea == nil {
            let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInActiveApp, .inVisibleRect], owner: self, userInfo: nil)
            addTrackingArea(area)
            handTrackingArea = area
        }
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        if isClickable(event) { NSCursor.pointingHand.set() }
    }

    /// True over a web link, a #channel, or a nickname that opens a menu.
    private func isClickable(_ event: NSEvent) -> Bool {
        guard let storage = textStorage, let index = clickedCharacter(event), index < storage.length else { return false }
        let attributes = storage.attributes(at: index, effectiveRange: nil)
        return attributes[.link] != nil
            || attributes[.citronChannel] != nil
            || (attributes[.citronNick] != nil && onNickAction != nil)
    }

    /// The character under the mouse, only if the click is on its glyph.
    private func clickedCharacter(_ event: NSEvent) -> Int? {
        guard let layoutManager, let textContainer else { return nil }
        var point = convert(event.locationInWindow, from: nil)
        point.x -= textContainerOrigin.x
        point.y -= textContainerOrigin.y
        let glyph = layoutManager.glyphIndex(for: point, in: textContainer)
        let rect = layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: textContainer)
        guard rect.contains(point) else { return nil }
        return layoutManager.characterIndexForGlyph(at: glyph)
    }

    private func showMenu(for nick: String, event: NSEvent) {
        menuNick = nick
        let menu = NSMenu()
        let title = NSMenuItem(title: nick, action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        menu.addItem(.separator())
        for action in [MemberAction.query, .whois, .copy, .insert] {
            menu.addItem(item(action))
        }
        let ctcp = NSMenuItem(title: "CTCP", action: nil, keyEquivalent: "")
        let ctcpMenu = NSMenu()
        for action in [MemberAction.ctcpVersion, .ctcpPing, .ctcpTime] {
            ctcpMenu.addItem(item(action))
        }
        ctcp.submenu = ctcpMenu
        menu.addItem(ctcp)
        menu.addItem(item(isIgnored?(nick) == true ? .unignore : .ignore))
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    private func item(_ action: MemberAction) -> NSMenuItem {
        let item = NSMenuItem(title: action.title, action: #selector(nickMenuChosen(_:)), keyEquivalent: "")
        item.target = self
        item.tag = action.rawValue
        return item
    }

    @objc private func nickMenuChosen(_ sender: NSMenuItem) {
        guard let nick = menuNick, let action = MemberAction(rawValue: sender.tag) else { return }
        onNickAction?(action, nick)
    }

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

extension NSAttributedString.Key {
    /// A nickname in the messages (value: the nick); click for its menu.
    static let citronNick = NSAttributedString.Key("CitronNick")
    /// A channel name in the messages (value: the channel); click to join.
    static let citronChannel = NSAttributedString.Key("CitronChannel")
    /// A date line or "earlier messages" line (value: the rule's NSColor);
    /// `DividerLayoutManager` draws a hairline on each side of the text.
    static let citronDivider = NSAttributedString.Key("CitronDivider")
}

extension Notification.Name {
    /// Posted by the message log when the user types there; the input box takes over.
    static let citronTypeIntoInput = Notification.Name("CitronTypeIntoInput")
    /// Ctrl+K in the message box: show the colour palette.
    static let citronShowColorPalette = Notification.Name("CitronShowColorPalette")
    /// The formatting buttons / palette: insert codes in the message box.
    /// userInfo: "code" + optional "close", or "colour" ("04" or "04,08").
    static let citronInsertFormatting = Notification.Name("CitronInsertFormatting")
}

/// Turns a `ChatLine` into styled text for the log, using the current theme.
@MainActor
enum LineRenderer {
    private static let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// The View → Mark Scrollback line: "──── marked ────", centred.
    static func marker(style: RenderStyle) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.paragraphSpacing = style.paragraph.paragraphSpacing
        let rule = String(repeating: "─", count: 14)
        return NSAttributedString(string: "\(rule)  marked  \(rule)\n", attributes: [
            .font: style.timeFont,
            .foregroundColor: style.link,
            .paragraphStyle: paragraph,
        ])
    }

    /// A date line or "Above: earlier messages from your logs": the text
    /// centred, no timestamp; the layout manager draws the rule either side.
    static func divider(_ text: String, style: RenderStyle) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.paragraphSpacing = style.paragraph.paragraphSpacing + 2
        paragraph.paragraphSpacingBefore = 2
        let attributes: [NSAttributedString.Key: Any] = [
            .font: style.timeFont,
            .foregroundColor: style.events,
            .paragraphStyle: paragraph,
        ]
        let result = NSMutableAttributedString(string: text, attributes: attributes.merging([
            .citronDivider: style.events.withAlphaComponent(0.4),
        ]) { $1 })
        result.append(NSAttributedString(string: "\n", attributes: attributes))
        return result
    }

    static func render(_ line: ChatLine, style: RenderStyle) -> NSAttributedString {
        if line.isDivider { return divider(line.text, style: style) }
        let result = NSMutableAttributedString()
        let base: [NSAttributedString.Key: Any] = [
            .font: style.font,
            .foregroundColor: style.text,
            .paragraphStyle: style.paragraph,
        ]

        if let time = style.time(line.date) {
            result.append(NSAttributedString(
                string: time,
                attributes: base.merging([.font: style.timeFont, .foregroundColor: style.timestamp]) { $1 }
            ))
        }

        let nick = line.nick ?? ""
        let nickColor = style.nickColor(nick, isSelf: line.isSelf)
        switch line.kind {
        case .message:
            // "<nick ★>", "nick ★:" — the star sits inside the nickname style.
            let shownNick = style.nickStyle.format(line.isSelf && style.markOwnNick ? nick + " ★" : nick)
            result.append(NSAttributedString(string: shownNick, attributes: base.merging([
                .font: style.boldFont, .foregroundColor: nickColor,
                .citronNick: nick, .cursor: NSCursor.pointingHand,
            ]) { $1 }))
            result.append(NSAttributedString(string: "  ", attributes: base))
            result.append(formatted(line.text, base: base, style: style))
        case .action:
            result.append(NSAttributedString(string: "• \(nick) ", attributes: base.merging([
                .font: style.italicFont, .foregroundColor: nickColor,
                .citronNick: nick, .cursor: NSCursor.pointingHand,
            ]) { $1 }))
            result.append(formatted(line.text, base: base.merging([.font: style.italicFont]) { $1 }, style: style))
        case .notice:
            result.append(NSAttributedString(string: "-\(nick)- ", attributes: base.merging([
                .font: style.boldFont, .foregroundColor: style.notice,
            ]) { $1 }))
            result.append(formatted(line.text, base: base, style: style))
        case .error:
            result.append(formatted(line.text, base: base.merging([.foregroundColor: style.error]) { $1 }, style: style))
        case .join, .part, .quit, .kick, .nick, .topic, .mode, .info:
            result.append(formatted(line.text, base: base.merging([.foregroundColor: style.events]) { $1 }, style: style))
        }

        // Links only in real messages: join/quit lines contain user@host,
        // which must not become email links (and skipping them is faster).
        switch line.kind {
        case .message, .action, .notice, .topic, .info, .error:
            addLinks(to: result)
            addChannelLinks(to: result, style: style)
        case .join, .part, .quit, .kick, .nick, .mode:
            break
        }
        if line.isHighlight {
            result.addAttribute(.backgroundColor, value: style.highlight, range: NSRange(location: 0, length: result.length))
        }
        result.append(NSAttributedString(string: "\n", attributes: base))
        return result
    }

    /// Message text with mIRC bold/italic/underline/colours applied.
    private static func formatted(_ text: String, base: [NSAttributedString.Key: Any], style: RenderStyle) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let baseFont = base[.font] as? NSFont ?? style.font
        let baseColor = base[.foregroundColor] as? NSColor ?? style.text
        for run in IRCFormatting.parse(text) {
            var attributes = base
            let runStyle = run.style
            var font = runStyle.monospace ? style.monospacedFont : baseFont
            if runStyle.bold { font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask) }
            if runStyle.italic { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }
            attributes[.font] = font
            if runStyle.underline { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
            if runStyle.strikethrough { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            var foreground = readableForeground(runStyle, on: style.background) ?? baseColor
            var background = runStyle.background.flatMap(color)
            if runStyle.reverse {
                let swapped = background ?? style.background ?? NSColor.textBackgroundColor
                background = foreground
                foreground = swapped
            }
            attributes[.foregroundColor] = foreground
            if let background { attributes[.backgroundColor] = background }
            result.append(NSAttributedString(string: run.text, attributes: attributes))
        }
        return result
    }

    /// A #channel or &channel name in text (also used by the topic bar).
    static let channelPattern = try? NSRegularExpression(pattern: "(?<![\\w#&])[#&][^\\s,:;!?\\x07\\x02\\x03\\x0F\\x16\\x1D\\x1F]*[^\\s,:;.!?\\)\\]\\x07]")

    /// "#channel" in a message becomes clickable (underlined, link colour).
    private static func addChannelLinks(to text: NSMutableAttributedString, style: RenderStyle) {
        guard let channelPattern else { return }
        let string = text.string
        for match in channelPattern.matches(in: string, range: NSRange(location: 0, length: (string as NSString).length)) {
            guard text.attribute(.link, at: match.range.location, effectiveRange: nil) == nil else { continue }
            let name = (string as NSString).substring(with: match.range)
            text.addAttributes([
                .citronChannel: name,
                .foregroundColor: style.link,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .cursor: NSCursor.pointingHand,
            ], range: match.range)
        }
    }

    private static func addLinks(to text: NSMutableAttributedString) {
        guard let linkDetector else { return }
        let string = text.string
        for match in linkDetector.matches(in: string, range: NSRange(location: 0, length: (string as NSString).length)) {
            if let url = match.url, LinkRules.shouldLink((string as NSString).substring(with: match.range)) {
                text.addAttribute(.link, value: url, range: match.range)
            }
        }
    }

    /// Restyles the message box's text in place, so you see bold, colours
    /// etc. while typing. The control codes stay in the text (invisible).
    static func applyLiveFormatting(to storage: NSTextStorage, font: NSFont, color baseColor: NSColor) {
        let full = NSRange(location: 0, length: storage.length)
        storage.beginEditing()
        storage.setAttributes([.font: font, .foregroundColor: baseColor], range: full)
        for run in IRCFormatting.annotate(storage.string) where !run.isCode {
            let range = NSRange(location: run.location, length: run.length)
            guard NSMaxRange(range) <= storage.length else { continue }
            let runStyle = run.style
            var runFont = runStyle.monospace ? NSFont.monospacedSystemFont(ofSize: font.pointSize, weight: .regular) : font
            if runStyle.bold { runFont = NSFontManager.shared.convert(runFont, toHaveTrait: .boldFontMask) }
            if runStyle.italic { runFont = NSFontManager.shared.convert(runFont, toHaveTrait: .italicFontMask) }
            var attributes: [NSAttributedString.Key: Any] = [.font: runFont]
            if runStyle.underline { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
            if runStyle.strikethrough { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            var foreground = readableForeground(runStyle, on: nil) ?? baseColor
            var background = runStyle.background.flatMap(color)
            if runStyle.reverse {
                let swapped = background ?? NSColor.textBackgroundColor
                background = foreground
                foreground = swapped
            }
            attributes[.foregroundColor] = foreground
            if let background { attributes[.backgroundColor] = background }
            storage.addAttributes(attributes, range: range)
        }
        storage.endEditing()
    }

    /// A run's text colour, made readable on the log's background
    /// (`nil` background = the window's, Light or Dark). Left exactly as
    /// sent when the sender also chose a background colour.
    static func readableForeground(_ runStyle: IRCTextStyle, on background: NSColor?) -> NSColor? {
        guard let foreground = runStyle.foreground.flatMap(color) else { return nil }
        guard runStyle.background == nil, !runStyle.reverse else { return foreground }
        return ReadableColor.adjusted(foreground, on: background)
    }

    /// The classic 16 mIRC colours; others fall back to the default colour.
    static func color(_ color: IRCColor) -> NSColor? {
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
