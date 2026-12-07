import AppKit
import SwiftUI

/// Keys the input box lets its owner handle first (for the command helper).
enum InputSpecialKey {
    case up, down, tab, enter, escape
}

/// What the owner did with a special key.
enum InputKeyResult {
    /// Not handled: the input box does its normal thing (history, completion, send).
    case notHandled
    /// Handled, nothing else to do.
    case handled
    /// Handled: replace the text (cursor goes to the end).
    case replace(String)
}

/// The message box. A plain NSTextField so the keys behave like mIRC/LimeChat:
/// Return sends, ↑/↓ browse what you typed before, Tab completes nicknames,
/// Ctrl+B/K/U/I/R/O insert mIRC formatting codes.
struct ChatInputField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var onSubmit: () -> Void
    /// ↑ (`up == true`) or ↓. Return the text to show, or nil to leave it.
    var onHistory: (_ up: Bool, _ current: String) -> String?
    /// Tab. Return the completed text, or nil if nothing matches.
    var onComplete: (_ current: String) -> String?
    /// Any other edit.
    var onEdit: () -> Void
    /// Asked first for ↑ ↓ Tab Return Esc (used by the command helper).
    var onSpecialKey: (_ key: InputSpecialKey, _ current: String) -> InputKeyResult = { _, _ in .notHandled }
    /// Theme text colour and font (nil = system).
    var textColor: NSColor? = nil
    var font: NSFont? = nil
    /// ⌘V with several lines on the clipboard: show them first (paste dialog).
    var onMultilinePaste: ((String) -> Void)? = nil

    /// mIRC formatting shortcuts (Ctrl + key → control code).
    nonisolated static let formattingKeys: [String: String] = [
        "b": "\u{02}", // bold
        "k": "\u{03}", // colour
        "u": "\u{1F}", // underline
        "i": "\u{1D}", // italic
        "r": "\u{16}", // reverse
        "o": "\u{0F}", // plain
    ]

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .preferredFont(forTextStyle: .body)
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.placeholderString = placeholder
        // Live formatting: the editor keeps the bold/colour attributes we set.
        field.allowsEditingTextAttributes = true
        field.delegate = context.coordinator
        DispatchQueue.main.async {
            field.window?.makeFirstResponder(field)
        }
        // Typing while the message log has focus lands here.
        context.coordinator.typingObserver = NotificationCenter.default.addObserver(
            forName: .citronTypeIntoInput,
            object: nil,
            queue: .main
        ) { [weak field] notification in
            let text = notification.userInfo?["text"] as? String
            MainActor.assumeIsolated {
                guard let field, let text, field.window != nil else { return }
                field.window?.makeFirstResponder(field)
                (field.currentEditor() as? NSTextView)?.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
            }
        }
        // The B / I / U buttons and the colour palette.
        context.coordinator.formattingObserver = NotificationCenter.default.addObserver(
            forName: .citronInsertFormatting,
            object: nil,
            queue: .main
        ) { [weak field, weak coordinator = context.coordinator] notification in
            let code = notification.userInfo?["code"] as? String
            let close = notification.userInfo?["close"] as? String
            let colour = notification.userInfo?["colour"] as? String
            MainActor.assumeIsolated {
                guard let field, let coordinator, field.window?.isKeyWindow == true else { return }
                var info: [AnyHashable: Any] = [:]
                if let code { info["code"] = code }
                if let close { info["close"] = close }
                if let colour { info["colour"] = colour }
                coordinator.insertFormatting(in: field, info: info)
            }
        }
        // Ctrl+B/K/U/I/R/O while typing here insert formatting codes.
        context.coordinator.keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak field, weak coordinator = context.coordinator] event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
            if flags == .command, key == "v",
               let text = NSPasteboard.general.string(forType: .string),
               text.contains(where: \.isNewline) {
                let handled = MainActor.assumeIsolated { () -> Bool in
                    guard let field, let coordinator,
                          let handler = coordinator.parent.onMultilinePaste,
                          let editor = field.currentEditor() as? NSTextView,
                          field.window?.firstResponder === editor else { return false }
                    handler(text)
                    return true
                }
                if handled { return nil }
            }
            guard flags == .control, let code = ChatInputField.formattingKeys[key] else { return event }
            let inserted = MainActor.assumeIsolated { () -> Bool in
                guard let field,
                      let editor = field.currentEditor() as? NSTextView,
                      field.window?.firstResponder === editor else { return false }
                editor.insertText(code, replacementRange: NSRange(location: NSNotFound, length: 0))
                return true
            }
            if inserted, key == "k" {
                // Ctrl+K: show the colour palette above the message box.
                NotificationCenter.default.post(name: .citronShowColorPalette, object: nil)
            }
            return inserted ? nil : event
        }
        return field
    }

    static func dismantleNSView(_ field: NSTextField, coordinator: Coordinator) {
        if let observer = coordinator.typingObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let monitor = coordinator.keyMonitor {
            NSEvent.removeMonitor(monitor)
        }
        if let observer = coordinator.formattingObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text {
            if let editor = field.currentEditor() as? NSTextView {
                editor.string = text
                editor.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
                context.coordinator.restyle(field)
            } else {
                field.stringValue = text
            }
        }
        field.placeholderString = placeholder
        let color = textColor ?? .labelColor
        if field.textColor != color {
            field.textColor = color
        }
        let font = font ?? .preferredFont(forTextStyle: .body)
        if field.font != font {
            field.font = font
        }
        // The caret must be visible on dark theme backgrounds.
        (field.currentEditor() as? NSTextView)?.insertionPointColor = color
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: ChatInputField
        var typingObserver: NSObjectProtocol?
        var formattingObserver: NSObjectProtocol?
        var keyMonitor: Any?

        init(parent: ChatInputField) {
            self.parent = parent
        }

        func controlTextDidBeginEditing(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            (field.currentEditor() as? NSTextView)?.insertionPointColor = parent.textColor ?? .labelColor
            restyle(field)
        }

        /// Shows bold, colours etc. in the message box as you type.
        func restyle(_ field: NSTextField) {
            guard let editor = field.currentEditor() as? NSTextView, !editor.hasMarkedText(),
                  let storage = editor.textStorage else { return }
            LineRenderer.applyLiveFormatting(
                to: storage,
                font: parent.font ?? .preferredFont(forTextStyle: .body),
                color: parent.textColor ?? .labelColor
            )
        }

        /// B / I / U buttons and the colour palette. With a selection, the
        /// code wraps it; without, it's inserted for what you type next. A
        /// colour right after Ctrl+K only adds its number.
        func insertFormatting(in field: NSTextField, info: [AnyHashable: Any]) {
            if field.currentEditor() == nil {
                field.window?.makeFirstResponder(field)
            }
            guard let editor = field.currentEditor() as? NSTextView else { return }
            let range = editor.selectedRange()
            let text = editor.string as NSString
            var open = info["code"] as? String ?? ""
            var close = info["close"] as? String
            if let colour = info["colour"] as? String {
                let afterCtrlK = range.length == 0 && range.location > 0
                    && text.substring(with: NSRange(location: range.location - 1, length: 1)) == "\u{03}"
                open = afterCtrlK ? colour : "\u{03}" + colour
                close = "\u{03}"
            }
            guard !open.isEmpty else { return }
            if range.length > 0, let close {
                editor.insertText(open + text.substring(with: range) + close, replacementRange: range)
            } else {
                editor.insertText(open, replacementRange: range)
            }
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            restyle(field)
            parent.text = field.stringValue
            parent.onEdit()
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            let special: InputSpecialKey? = switch selector {
            case #selector(NSResponder.insertNewline(_:)): .enter
            case #selector(NSResponder.moveUp(_:)): .up
            case #selector(NSResponder.moveDown(_:)): .down
            case #selector(NSResponder.insertTab(_:)): .tab
            case #selector(NSResponder.cancelOperation(_:)): .escape
            default: nil
            }
            guard let special else { return false }

            switch parent.onSpecialKey(special, textView.string) {
            case .handled:
                return true
            case .replace(let value):
                replace(textView, with: value)
                return true
            case .notHandled:
                break
            }

            switch special {
            case .enter:
                parent.text = textView.string
                parent.onSubmit()
            case .up:
                if let value = parent.onHistory(true, textView.string) { replace(textView, with: value) }
            case .down:
                if let value = parent.onHistory(false, textView.string) { replace(textView, with: value) }
            case .tab:
                if let value = parent.onComplete(textView.string) { replace(textView, with: value) }
            case .escape:
                return false
            }
            return true
        }

        private func replace(_ textView: NSTextView, with value: String) {
            textView.string = value
            textView.setSelectedRange(NSRange(location: (value as NSString).length, length: 0))
            parent.text = value
        }
    }
}
