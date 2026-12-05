import AppKit
import SessionKit
import SwiftUI

/// Citron → Settings… (⌘,)
struct SettingsView: View {
    var body: some View {
        TabView {
            AppearanceSettingsView()
                .tabItem { Label("Appearance", systemImage: "paintpalette") }
        }
        .frame(width: 620, height: 640)
    }
}

/// Theme, font and message layout, with a live preview.
private struct AppearanceSettingsView: View {
    @Bindable private var store = AppearanceStore.shared

    var body: some View {
        Form {
            Section {
                ThemePreview(style: store.style, showJoinsParts: store.showJoinsParts)
                    .frame(height: 210)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
            }

            Section("Theme") {
                Picker("Theme", selection: $store.themeID) {
                    ForEach(Theme.builtIn) { theme in
                        Text(theme.name).tag(theme.id)
                    }
                }
            }

            Section("Font") {
                Picker("Font", selection: fontBinding) {
                    Text("Theme default (\(themeFontName))").tag("")
                    Text("System").tag("system")
                    Text("System Monospaced").tag("monospaced")
                    Divider()
                    ForEach(fontFamilies, id: \.self) { family in
                        Text(family).tag(family)
                    }
                }
                Stepper(value: sizeBinding, in: 9...32, step: 1) {
                    LabeledContent("Size", value: "\(Int(store.fontSize ?? store.theme.fontSize)) pt")
                }
                Button("Use Theme Font and Size") { store.resetFont() }
                    .disabled(store.fontName == nil && store.fontSize == nil)
            }

            Section("Messages") {
                Picker("Line spacing", selection: $store.lineSpacing) {
                    ForEach(LineSpacing.allCases) { Text($0.label).tag($0) }
                }
                Picker("Timestamps", selection: $store.timestampFormat) {
                    ForEach(TimestampFormat.allCases) { Text($0.label).tag($0) }
                }
                Picker("Nicknames", selection: $store.nickStyle) {
                    ForEach(NickStyle.allCases) { Text($0.label).tag($0) }
                }
                Toggle("Colour nicknames", isOn: $store.colorNicknames)
                Toggle("Show joins, parts and quits", isOn: $store.showJoinsParts)
            }

            Section {
                Text("Your own themes with custom colours, and importing/exporting themes, are coming next.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var themeFontName: String {
        switch store.theme.fontName {
        case nil: "System"
        case "monospaced": "System Monospaced"
        case let name?: name
        }
    }

    /// "" = theme default, "system" = system font (stored as nil font name
    /// is "theme default", so "system" needs its own marker).
    private var fontBinding: Binding<String> {
        Binding(
            get: { store.fontName ?? "" },
            set: { store.fontName = $0.isEmpty ? nil : $0 }
        )
    }

    private var sizeBinding: Binding<Double> {
        Binding(
            get: { store.fontSize ?? store.theme.fontSize },
            set: { store.fontSize = $0 }
        )
    }

    private var fontFamilies: [String] {
        NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }
    }
}

/// A few sample lines in the current style.
private struct ThemePreview: View {
    let style: RenderStyle
    let showJoinsParts: Bool

    private static let key = BufferRef(serverID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, bufferID: "#preview")

    var body: some View {
        MessageLogView(cacheKey: Self.key, lines: lines, findCommand: nil, style: style)
    }

    private var lines: [ChatLine] {
        let now = Date()
        let all = [
            ChatLine(id: 1, date: now.addingTimeInterval(-300), kind: .topic, nick: nil, text: "Topic: Welcome to #citron — a native IRC client for macOS"),
            ChatLine(id: 2, date: now.addingTimeInterval(-240), kind: .join, nick: nil, text: "alice (~alice@example.org) joined."),
            ChatLine(id: 3, date: now.addingTimeInterval(-200), kind: .message, nick: "alice", text: "Morning! Has anyone tried the new build?"),
            ChatLine(id: 4, date: now.addingTimeInterval(-160), kind: .message, nick: "you", text: "Yes, it's fast \u{02}and\u{02} \u{03}4colourful\u{03} 🍋", isSelf: true),
            ChatLine(id: 5, date: now.addingTimeInterval(-120), kind: .action, nick: "bob", text: "waves"),
            ChatLine(id: 6, date: now.addingTimeInterval(-90), kind: .message, nick: "carol", text: "you: details at https://github.com/ridzria/citron-irc", isHighlight: true),
            ChatLine(id: 7, date: now.addingTimeInterval(-60), kind: .notice, nick: "ChanServ", text: "You have been opped in #citron."),
            ChatLine(id: 8, date: now.addingTimeInterval(-30), kind: .quit, nick: nil, text: "dave quit (Ping timeout)."),
            ChatLine(id: 9, date: now, kind: .error, nick: nil, text: "Cannot send to channel (+m)."),
        ]
        return showJoinsParts ? all : all.filter { $0.kind != .join && $0.kind != .quit && $0.kind != .part }
    }
}
