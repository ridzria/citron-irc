import IRCKit
import SwiftUI

/// B / I / U and colour buttons beside the message box (Settings →
/// Appearance → "Show formatting buttons"). With text selected they format
/// the selection; otherwise they switch the style on for what you type next.
struct FormattingButtons: View {
    static let settingKey = "input.showFormattingButtons"
    @Binding var showPalette: Bool

    var body: some View {
        HStack(spacing: 2) {
            button("B", font: .body.bold(), help: "Bold (⌃B)", code: "\u{02}")
            button("I", font: .body.italic(), help: "Italic (⌃I)", code: "\u{1D}")
            button("U", font: .body, underline: true, help: "Underline (⌃U)", code: "\u{1F}")
            Button {
                showPalette.toggle()
            } label: {
                Image(systemName: "paintpalette")
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.borderless)
            .help("Colour (⌃K)")
            .accessibilityLabel("Colour")
        }
        .foregroundStyle(.secondary)
    }

    private func button(_ title: String, font: Font, underline: Bool = false, help: String, code: String) -> some View {
        Button {
            FormattingInsert.post(code: code, close: code)
        } label: {
            Text(title)
                .font(font)
                .underline(underline)
                .frame(width: 22, height: 22)
        }
        .buttonStyle(.borderless)
        .help(help)
        .accessibilityLabel(help.components(separatedBy: " (").first ?? help)
    }
}

/// The 16 mIRC colours above the message box. Click: text colour.
/// ⇧-click: background. "Plain" ends the colour. Esc closes it.
struct ColorPalette: View {
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Colour").font(.caption.weight(.semibold))
                Spacer()
                Text("⇧-click for background").font(.caption2).foregroundStyle(.secondary)
            }
            ForEach(0..<2) { row in
                HStack(spacing: 6) {
                    ForEach(0..<8) { column in
                        swatch(row * 8 + column)
                    }
                }
            }
            HStack {
                Button("Plain") {
                    FormattingInsert.post(code: "\u{03}", close: nil)
                    onDone()
                }
                .help("End the colour here")
                Spacer()
                Button("Close", action: onDone)
            }
            .controlSize(.small)
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .shadow(radius: 6, y: 2)
        .frame(width: 252)
    }

    private func swatch(_ number: Int) -> some View {
        Button {
            let background = NSEvent.modifierFlags.contains(.shift)
            let digits = String(format: "%02d", number)
            FormattingInsert.post(colour: background ? "99,\(digits)" : digits)
            onDone()
        } label: {
            RoundedRectangle(cornerRadius: 4)
                .fill(Color(nsColor: LineRenderer.color(.palette(number)) ?? .clear))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.separator))
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .help("\(number) \(IRCFormatting.colorNames[number])")
        .accessibilityLabel("\(IRCFormatting.colorNames[number]), colour \(number)")
    }
}

/// Asks the message box to insert formatting codes.
enum FormattingInsert {
    static func post(code: String, close: String?) {
        var info: [String: String] = ["code": code]
        if let close { info["close"] = close }
        NotificationCenter.default.post(name: .citronInsertFormatting, object: nil, userInfo: info)
    }

    /// "04" (text colour) or "99,08" (background only).
    static func post(colour: String) {
        NotificationCenter.default.post(name: .citronInsertFormatting, object: nil, userInfo: ["colour": colour])
    }
}
