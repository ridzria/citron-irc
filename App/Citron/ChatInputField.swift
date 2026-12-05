import AppKit
import SwiftUI

/// The message box. A plain NSTextField so the keys behave like mIRC/LimeChat:
/// Return sends, ↑/↓ browse what you typed before, Tab completes nicknames.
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
        return field
    }

    static func dismantleNSView(_ field: NSTextField, coordinator: Coordinator) {
        if let observer = coordinator.typingObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text {
            field.stringValue = text
        }
        field.placeholderString = placeholder
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: ChatInputField
        var typingObserver: NSObjectProtocol?

        init(parent: ChatInputField) {
            self.parent = parent
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.text = field.stringValue
            parent.onEdit()
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertNewline(_:)):
                parent.text = textView.string
                parent.onSubmit()
                return true
            case #selector(NSResponder.moveUp(_:)):
                if let value = parent.onHistory(true, textView.string) { replace(textView, with: value) }
                return true
            case #selector(NSResponder.moveDown(_:)):
                if let value = parent.onHistory(false, textView.string) { replace(textView, with: value) }
                return true
            case #selector(NSResponder.insertTab(_:)):
                if let value = parent.onComplete(textView.string) { replace(textView, with: value) }
                return true
            default:
                return false
            }
        }

        private func replace(_ textView: NSTextView, with value: String) {
            textView.string = value
            textView.setSelectedRange(NSRange(location: (value as NSString).length, length: 0))
            parent.text = value
        }
    }
}
