import AppKit
import LogKit
import SessionKit
import SwiftUI

/// Citron → Settings… (⌘,)
struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("General", systemImage: "gearshape") }
            AppearanceSettingsView()
                .tabItem { Label("Appearance", systemImage: "paintpalette") }
            NotificationSettingsView()
                .tabItem { Label("Notifications", systemImage: "bell.badge") }
            LogsSettingsView()
                .tabItem { Label("Logs", systemImage: "archivebox") }
            AboutSettingsView()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 620, height: 640)
    }
}

/// Settings → General.
private struct GeneralSettingsView: View {
    @AppStorage(QuitSettings.confirmKey) private var confirmQuit = true
    @State private var checksForUpdates = Updater.shared.automaticallyChecks

    var body: some View {
        Form {
            Section("Updates") {
                Toggle("Check for updates automatically", isOn: $checksForUpdates)
                    .disabled(!Updater.shared.isAvailable)
                    .onChange(of: checksForUpdates) { _, newValue in
                        Updater.shared.automaticallyChecks = newValue
                    }
                HStack {
                    Text(Updater.shared.isAvailable
                         ? "When on, Citron checks once a day. Updates are verified before they're installed."
                         : "Updates are off in development and demo builds.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Check Now") { Updater.shared.checkForUpdates() }
                        .disabled(!Updater.shared.isAvailable)
                }
            }
            Section("Quitting") {
                Toggle("Ask before quitting while connected", isOn: $confirmQuit)
                Text("When you quit, Citron disconnects every server first so your leaving comment is sent.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// Settings → Notifications: words highlighted like your nickname.
private struct NotificationSettingsView: View {
    @State private var events = EventSettings.all
    @AppStorage(EventSettings.bounceKey) private var bounceOnPrivateMessage = true
    @AppStorage(EventSettings.quietKey) private var quietWhileActive = false
    @AppStorage(EventSettings.autoJoinKey) private var joinWhenInvited = false
    @State private var words = HighlightSettings.words
    @State private var newWord = ""
    @State private var selection: String?

    var body: some View {
        Form {
            Section {
                ForEach(ChatEvent.Kind.allCases, id: \.self) { kind in
                    LabeledContent(EventSettings.title(kind)) {
                        HStack(spacing: 12) {
                            Toggle("Notify", isOn: notifyBinding(kind))
                            Picker("Sound", selection: soundBinding(kind)) {
                                Text("No sound").tag("")
                                Text("Default").tag("Default")
                                Divider()
                                ForEach(EventSettings.sounds, id: \.self) { Text($0).tag($0) }
                            }
                            .labelsHidden()
                            .fixedSize()
                            .frame(width: 140, alignment: .trailing)
                        }
                    }
                }
            } header: {
                Text("Events")
            } footer: {
                Text("Choose a sound to hear it. Notifications for a conversation you're looking at are skipped.")
            }
            Section {
                Toggle("Bounce the Dock icon on private messages", isOn: $bounceOnPrivateMessage)
                Toggle("Don't notify while Citron is in front", isOn: $quietWhileActive)
                Toggle("Join a channel automatically when invited", isOn: $joinWhenInvited)
            }
            Section {
                List(selection: $selection) {
                    ForEach(words, id: \.self) { word in
                        Text(word).tag(word)
                    }
                }
                .frame(minHeight: 160)
                .overlay {
                    if words.isEmpty {
                        Text("Only your nickname is highlighted.").foregroundStyle(.secondary)
                    }
                }
                HStack {
                    TextField("Word or phrase", text: $newWord, prompt: Text("Type a word or phrase to add"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: .infinity)
                        .onSubmit(add)
                    Button("Add", action: add)
                        .disabled(newWord.trimmingCharacters(in: .whitespaces).isEmpty)
                    Button("Remove") {
                        words.removeAll { $0 == selection }
                        selection = nil
                        HighlightSettings.words = words
                    }
                    .disabled(selection == nil)
                }
            } header: {
                Text("Highlight words")
            } footer: {
                Text("Messages containing these words are highlighted and notified, like your nickname. Whole words only; capitals don't matter.")
            }
        }
        .formStyle(.grouped)
    }

    private func notifyBinding(_ kind: ChatEvent.Kind) -> Binding<Bool> {
        Binding(
            get: { events[kind]?.notify ?? false },
            set: { value in
                events[kind, default: EventSettings.defaultSetting(kind)].notify = value
                EventSettings.all = events
            }
        )
    }

    private func soundBinding(_ kind: ChatEvent.Kind) -> Binding<String> {
        Binding(
            get: { events[kind]?.sound ?? "" },
            set: { value in
                events[kind, default: EventSettings.defaultSetting(kind)].sound = value
                EventSettings.all = events
                EventSettings.play(value) // preview
            }
        )
    }

    private func add() {
        let word = newWord.trimmingCharacters(in: .whitespaces)
        guard !word.isEmpty else { return }
        if !words.contains(where: { $0.lowercased() == word.lowercased() }) {
            words.append(word)
            HighlightSettings.words = words
        }
        newWord = ""
    }
}

/// Theme, font and message layout, with a live preview.
private struct AppearanceSettingsView: View {
    @Bindable private var store = AppearanceStore.shared
    @AppStorage(FormattingButtons.settingKey) private var showFormattingButtons = true

    var body: some View {
        Form {
            Section {
                ThemePreview(key: ThemePreview.settingsKey, style: store.style, showJoinsParts: store.showJoinsParts)
                    .frame(height: 210)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
            }

            Section("Theme") {
                Picker("Theme", selection: $store.themeID) {
                    ForEach(Theme.builtIn) { theme in
                        Text(theme.name).tag(theme.id)
                    }
                    if !store.customThemes.isEmpty {
                        Divider()
                        ForEach(store.customThemes) { theme in
                            Text(theme.name).tag(theme.id)
                        }
                    }
                }
                HStack {
                    Button("Duplicate") { editing = store.duplicateCurrentTheme() }
                    Button("Edit…") { editing = store.theme }
                        .disabled(!store.isCustom(store.themeID))
                    Button("Delete…") { confirmingDelete = true }
                        .disabled(!store.isCustom(store.themeID))
                    Spacer()
                    Button("Import…", action: importTheme)
                    Button("Export…", action: exportTheme)
                }
                if !store.isCustom(store.themeID) {
                    Text("Built-in themes can't be changed. Click Duplicate to make your own copy, then Edit… its colours.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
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
                Toggle("Mark your own messages with ★", isOn: $store.markOwnNick)
                Toggle("Show formatting buttons (B, I, U, colour) by the message box", isOn: $showFormattingButtons)
                Toggle("Show joins, parts and quits", isOn: $store.showJoinsParts)
            }

        }
        .formStyle(.grouped)
        .sheet(item: $editing) { theme in
            ThemeEditorView(theme: theme) { edited in
                store.saveTheme(edited)
                editing = nil
            } onCancel: {
                editing = nil
            }
        }
        .confirmationDialog(
            "Delete the theme “\(store.theme.name)”?",
            isPresented: $confirmingDelete,
            titleVisibility: .visible
        ) {
            Button("Delete Theme", role: .destructive) { store.deleteTheme(id: store.themeID) }
        } message: {
            Text("You can't undo this. Export it first if you want to keep a copy.")
        }
        .alert("Couldn't import theme", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK") { importError = nil }
        } message: {
            Text(importError ?? "")
        }
    }

    @State private var editing: Theme?
    @State private var confirmingDelete = false
    @State private var importError: String?

    private func importTheme() {
        let panel = NSOpenPanel()
        // Any file can be picked; importTheme checks it really is a theme.
        // (Restricting by type greyed out exported files on some setups.)
        panel.allowedContentTypes = []
        panel.allowsMultipleSelection = false
        panel.message = "Choose a Citron theme (.citrontheme)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.importTheme(from: url)
        } catch {
            importError = "That file isn't a Citron theme (\(error.localizedDescription))."
        }
    }

    private func exportTheme() {
        let theme = store.theme
        let panel = NSSavePanel()
        panel.allowedContentTypes = [Theme.fileType]
        panel.nameFieldStringValue = theme.name.replacingOccurrences(of: "/", with: "-") + ".citrontheme"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? store.exportTheme(theme, to: url)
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
    let key: BufferRef
    let style: RenderStyle
    let showJoinsParts: Bool

    static let settingsKey = BufferRef(serverID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, bufferID: "#preview")
    static let editorKey = BufferRef(serverID: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, bufferID: "#preview")

    var body: some View {
        MessageLogView(cacheKey: key, lines: lines, findCommand: nil, style: style)
            .background(style.background.map { Color(nsColor: $0) } ?? .clear)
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

/// Edit a custom theme: name, every colour, nickname colours, font.
private struct ThemeEditorView: View {
    @State private var draft: Theme
    let onSave: (Theme) -> Void
    let onCancel: () -> Void

    init(theme: Theme, onSave: @escaping (Theme) -> Void, onCancel: @escaping () -> Void) {
        _draft = State(initialValue: theme)
        self.onSave = onSave
        self.onCancel = onCancel
    }

    /// Citron's own nickname colours, as a starting point for a custom list.
    private static let defaultNickColors = [
        "#007AFF", "#34C759", "#FF9500", "#FF2D55", "#AF52DE", "#30B0C7", "#5856D6", "#00C7BE", "#32ADE6", "#A2845E",
    ]

    var body: some View {
        VStack(spacing: 0) {
            ThemePreview(
                key: ThemePreview.editorKey,
                style: AppearanceStore.shared.previewStyle(for: draft),
                showJoinsParts: true
            )
            .frame(height: 190)
            Divider()
            Form {
                TextField("Name", text: $draft.name)
                Section("Colours (System = follow macOS Light/Dark)") {
                    ColorRow(title: "Background", hex: $draft.background, fallback: .textBackgroundColor)
                    ColorRow(title: "Text", hex: $draft.text, fallback: .labelColor)
                    ColorRow(title: "Joins, parts, info", hex: $draft.events, fallback: .secondaryLabelColor)
                    ColorRow(title: "Timestamps", hex: $draft.timestamp, fallback: .tertiaryLabelColor)
                    ColorRow(title: "Links", hex: $draft.link, fallback: .linkColor)
                    ColorRow(title: "Mention highlight", hex: $draft.highlight, fallback: .systemYellow)
                    ColorRow(title: "Your nickname", hex: $draft.ownNick, fallback: .controlAccentColor)
                    ColorRow(title: "Notices", hex: $draft.notice, fallback: .systemOrange)
                    ColorRow(title: "Errors", hex: $draft.error, fallback: .systemRed)
                }
                Section("Nickname colours") {
                    Toggle("Use Citron's nickname colours", isOn: Binding(
                        get: { draft.nickColors == nil },
                        set: { draft.nickColors = $0 ? nil : (draft.nickColors ?? Self.defaultNickColors) }
                    ))
                    if let colors = draft.nickColors {
                        ScrollView(.horizontal) {
                            HStack {
                                ForEach(colors.indices, id: \.self) { index in
                                    ColorPicker("", selection: Binding(
                                        get: { Color(nsColor: NSColor(hex: colors[index]) ?? .labelColor) },
                                        set: { if let hex = $0.hexString, index < (draft.nickColors?.count ?? 0) { draft.nickColors?[index] = hex } }
                                    ), supportsOpacity: false)
                                    .labelsHidden()
                                }
                            }
                        }
                        HStack {
                            Button("Add Colour") { draft.nickColors?.append("#888888") }
                            Button("Remove Last") { _ = draft.nickColors?.popLast() }
                                .disabled(colors.count <= 1)
                        }
                    }
                }
                Section("Font") {
                    Picker("Font", selection: Binding(
                        get: { draft.fontName ?? "" },
                        set: { draft.fontName = $0.isEmpty ? nil : $0 }
                    )) {
                        Text("System").tag("")
                        Text("System Monospaced").tag("monospaced")
                        Divider()
                        ForEach(NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }, id: \.self) {
                            Text($0).tag($0)
                        }
                    }
                    Stepper(value: $draft.fontSize, in: 9...32, step: 1) {
                        LabeledContent("Size", value: "\(Int(draft.fontSize)) pt")
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Save") { onSave(draft) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding()
        }
        .frame(width: 560, height: 700)
    }
}

/// One colour: picker, plus "System" to follow macOS.
private struct ColorRow: View {
    let title: String
    @Binding var hex: String?
    let fallback: NSColor

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            if hex == nil {
                Text("System").foregroundStyle(.secondary)
            }
            ColorPicker("", selection: Binding(
                get: { Color(nsColor: NSColor(hex: hex) ?? fallback) },
                set: { hex = $0.hexString }
            ), supportsOpacity: false)
            .labelsHidden()
            Button("System") { hex = nil }
                .disabled(hex == nil)
        }
    }
}

/// Settings → Logs.
private struct LogsSettingsView: View {
    @AppStorage(LogSettings.restoreCountKey) private var restoreCount = 300
    @State private var confirmingDelete = false
    @State private var lineCount: Int?

    var body: some View {
        Form {
            Section {
                Text("Citron saves every channel and private conversation on this Mac, so you can search them (⇧⌘F) and see earlier messages after a restart. Turn logging off for a server in its Server Properties.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section("When Citron starts") {
                Picker("Show earlier messages", selection: $restoreCount) {
                    ForEach(LogSettings.restoreChoices, id: \.self) { count in
                        Text(count == 0 ? "None" : "Last \(count) lines").tag(count)
                    }
                }
            }
            Section("Storage") {
                LabeledContent("Saved lines", value: lineCount.map { $0.formatted() } ?? "…")
                LabeledContent("Location", value: LogSettings.folder.path(percentEncoded: false))
                HStack {
                    Button("Open Logs Folder") { LogSettings.openFolder() }
                    Spacer()
                    Button("Delete All Logs…", role: .destructive) { confirmingDelete = true }
                }
            }
        }
        .formStyle(.grouped)
        .task { await refreshCount() }
        .confirmationDialog("Delete all chat logs?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete All Logs", role: .destructive) {
                Task {
                    await AppLogStore.shared?.deleteAll()
                    await refreshCount()
                }
            }
        } message: {
            Text("Every saved line from every server will be removed from this Mac. You can't undo this.")
        }
    }

    private func refreshCount() async {
        lineCount = await AppLogStore.shared?.count()
    }
}
