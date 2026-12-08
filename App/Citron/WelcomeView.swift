import AppKit
import SessionKit
import SwiftUI

/// First launch (no servers yet): welcome, then either the LimeChat import
/// or a short setup — network, nickname, channels, theme — and connect.
struct WelcomeView: View {
    let model: AppModel

    private enum Page { case welcome, setup }

    @State private var page = Page.welcome
    @State private var presetIndex = 0
    @State private var host = ""
    @State private var port: UInt16 = 6697
    @State private var useTLS = true
    @State private var nickname = ""
    @State private var password = ""
    @State private var channels = ""
    @State private var themeID = AppearanceStore.shared.themeID

    private var presets: [ServerSettings] { ServerSettings.presets }
    private var isOther: Bool { presets[presetIndex].host.isEmpty }

    private var hasLimeChat: Bool {
        LimeChatImport.preferenceFiles(home: FileManager.default.homeDirectoryForCurrentUser)
            .contains { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
    }

    var body: some View {
        Group {
            switch page {
            case .welcome: welcomePage
            case .setup: setupPage
            }
        }
        .frame(width: 520)
    }

    // MARK: - Welcome

    private var welcomePage: some View {
        VStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text("Welcome to Citron")
                .font(.largeTitle.weight(.semibold))
            Text("A native IRC client for your Mac. Let's get you chatting.")
                .foregroundStyle(.secondary)
            VStack(spacing: 10) {
                if hasLimeChat {
                    Button {
                        model.isShowingWelcome = false
                        model.isShowingLimeChatImport = true
                    } label: {
                        Label("Import from LimeChat…", systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                    .buttonStyle(.borderedProminent)
                    Text("Brings over your servers, channels and passwords. LimeChat isn't changed.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if hasLimeChat {
                    Button {
                        page = .setup
                    } label: {
                        Label("Set Up a Network", systemImage: "network")
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                    .buttonStyle(.bordered)
                } else {
                    Button {
                        page = .setup
                    } label: {
                        Label("Set Up a Network", systemImage: "network")
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                    .buttonStyle(.borderedProminent)
                }
            }
            .frame(width: 300)
            .padding(.top, 8)
            Button("Skip for Now") { model.isShowingWelcome = false }
                .buttonStyle(.link)
                .padding(.top, 4)
        }
        .padding(32)
    }

    // MARK: - Setup

    private var setupPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                Section {
                    Picker("Network", selection: $presetIndex) {
                        ForEach(presets.indices, id: \.self) { index in
                            Text(presets[index].name.isEmpty ? "Other…" : presets[index].name).tag(index)
                        }
                    }
                    if isOther {
                        TextField("Address", text: $host, prompt: Text("irc.example.net"))
                        TextField("Port", value: $port, format: .number.grouping(.never))
                        Toggle("Use secure connection (TLS)", isOn: $useTLS)
                    }
                } footer: {
                    Text("Not sure? Libera.Chat is home to many open-source projects; Rizon and OFTC are friendly general networks.")
                }
                Section {
                    TextField("Nickname", text: $nickname, prompt: Text("Required"))
                    SecureField("NickServ password", text: $password, prompt: Text("Only if your nickname is registered"))
                    TextField("Join channels", text: $channels, prompt: Text("Optional, e.g. #citron"))
                } footer: {
                    if !nickname.isEmpty, !Self.isValidNickname(nickname) {
                        Text("Nicknames use letters, digits and - _ [ ] { } \\ | ^ `, and can't start with a digit or -.")
                            .foregroundStyle(.red)
                    }
                }
                Section {
                    Picker("Theme", selection: $themeID) {
                        ForEach(AppearanceStore.shared.allThemes) { theme in
                            Text(theme.name).tag(theme.id)
                        }
                    }
                } footer: {
                    Text("You can change this any time in Settings → Appearance.")
                }
            }
            .formStyle(.grouped)

            HStack {
                Button("Back") { page = .welcome }
                Spacer()
                Button("Connect") { connect() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canConnect)
            }
            .padding()
        }
    }

    private var canConnect: Bool {
        Self.isValidNickname(nickname) && (!isOther || !host.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    private func connect() {
        var settings = presets[presetIndex]
        settings.id = UUID()
        if isOther {
            settings.name = host.trimmingCharacters(in: .whitespaces)
            settings.host = settings.name
            settings.port = port
            settings.useTLS = useTLS
        }
        settings.nickname = nickname.trimmingCharacters(in: .whitespaces)
        settings.channels = channels
        settings.autoConnect = true
        AppearanceStore.shared.themeID = themeID
        model.addConfiguredServer(settings, nicknamePassword: password)
    }

    /// RFC 2812-style nickname: letter or special first, then letters,
    /// digits, specials or "-"; at most 30 characters.
    static func isValidNickname(_ nick: String) -> Bool {
        let trimmed = nick.trimmingCharacters(in: .whitespaces)
        return trimmed.range(of: #"^[A-Za-z\[\]\\`_^{|}][A-Za-z0-9\[\]\\`_^{|}-]{0,29}$"#, options: .regularExpression) != nil
    }
}

/// Shown above the messages when macOS is blocking Citron's notifications.
struct NotificationsBlockedBar: View {
    let onOpenSettings: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "bell.slash")
                .foregroundStyle(.orange)
            Text("macOS is blocking Citron's notifications, so you won't hear about mentions and private messages.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Open Notification Settings", action: onOpenSettings)
                .controlSize(.small)
            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.borderless)
            .help("Hide until Citron is opened again")
            .accessibilityLabel("Hide")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.orange.opacity(0.12))
    }
}

/// Above the conversation when this copy is a few months old and automatic
/// update checks are off (see `Updater`). Gentle: "Not Now" hides it for 30 days.
struct OldBuildBar: View {
    let onCheck: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.down.circle")
                .foregroundStyle(.tint)
            Text("This copy of Citron is a few months old. Newer versions fix bugs and add features.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Check for Updates", action: onCheck)
                .controlSize(.small)
            Button("Not Now", action: onDismiss)
                .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.accentColor.opacity(0.08))
    }
}
