import AppKit
import SessionKit
import SwiftUI
import UniformTypeIdentifiers

/// Server → Import from LimeChat…: a four-step assistant (servers, security,
/// passwords, review). LimeChat itself is never changed.
struct LimeChatImportView: View {
    let model: AppModel

    enum Step: Int, CaseIterable {
        case servers, security, passwords, review

        var title: String {
            switch self {
            case .servers: "Servers"
            case .security: "Security"
            case .passwords: "Passwords"
            case .review: "Review"
            }
        }
    }

    enum PasswordSource: Equatable {
        case none, settingsFile, keychain, typed
    }

    struct Row: Identifiable {
        let id = UUID()
        let original: LimeChatServer
        let alreadyAdded: Bool
        var isChosen: Bool
        /// Switch to port 6697 with TLS (offered for known networks).
        var useSecure: Bool
        var nicknamePassword: String
        var serverPassword: String
        var passwordSource: PasswordSource

        /// The secure port, if Citron can offer one for this server.
        var secureUpgrade: UInt16? {
            LimeChatImport.secureUpgrade(host: original.host, useTLS: original.useTLS)
        }

        /// The server as it will be imported.
        var result: LimeChatServer {
            var server = original
            if useSecure, let port = secureUpgrade {
                server.port = port
                server.useTLS = true
            }
            server.nicknamePassword = nicknamePassword.isEmpty ? nil : nicknamePassword
            server.serverPassword = serverPassword.isEmpty ? nil : serverPassword
            return server
        }
    }

    @State private var step = Step.servers
    @State private var rows: [Row] = []
    @State private var problem: String?
    @State private var keychainNote: String?
    /// LimeChat's Preferences → Event sounds and on/off choices.
    @State private var limeChatEvents = LimeChatEventSettings()
    @State private var copyEvents = true

    private var chosen: [Row] { rows.filter(\.isChosen) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            Divider()
            Group {
                switch step {
                case .servers: serversStep
                case .security: securityStep
                case .passwords: passwordsStep
                case .review: reviewStep
                }
            }
            .frame(maxWidth: .infinity, minHeight: 260, alignment: .topLeading)
            Divider()
            footer
        }
        .padding(20)
        .frame(width: 540)
        .onAppear(perform: loadDefaultFile)
    }

    // MARK: - Header and footer

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Import from LimeChat").font(.headline)
            HStack(spacing: 6) {
                ForEach(Step.allCases, id: \.self) { item in
                    Text("\(item.rawValue + 1). \(item.title)")
                        .font(.caption)
                        .fontWeight(item == step ? .semibold : .regular)
                        .foregroundStyle(item == step ? .primary : .secondary)
                    if item != .review {
                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }

    private var footer: some View {
        HStack {
            if step == .servers {
                Button("Choose File…") { chooseFile() }
            } else {
                Button("Back") { move(-1) }
            }
            Spacer()
            Button("Cancel", role: .cancel) { model.isShowingLimeChatImport = false }
                .keyboardShortcut(.cancelAction)
            if step == .review {
                Button("Import") { finish(connect: false) }
                Button("Import and Connect") { finish(connect: true) }
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Next") { move(1) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(chosen.isEmpty)
            }
        }
    }

    private func move(_ delta: Int) {
        guard let next = Step(rawValue: step.rawValue + delta) else { return }
        step = next
    }

    private func finish(connect: Bool) {
        if copyEvents, !limeChatEvents.isEmpty {
            EventSettings.apply(limeChatEvents)
        }
        model.importLimeChatServers(chosen.map(\.result), connect: connect)
    }

    // MARK: - 1. Servers

    @ViewBuilder
    private var serversStep: some View {
        if let problem {
            Text(problem)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else if rows.isEmpty {
            Text("LimeChat has no servers to import.").foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("Choose the servers to copy into Citron. LimeChat itself isn't changed.")
                    .foregroundStyle(.secondary)
                List {
                    ForEach($rows) { $row in
                        Toggle(isOn: $row.isChosen) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.original.name).fontWeight(.medium)
                                Text(details(row)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    private func details(_ row: Row) -> String {
        let server = row.original
        var parts = ["\(server.host):\(server.port)\(server.useTLS ? " (TLS)" : "")"]
        if !server.nickname.isEmpty { parts.append(server.nickname) }
        parts.append(channelSummary(server))
        if server.autoConnect { parts.append("connects at startup") }
        if row.alreadyAdded { parts.append("already in Citron") }
        return parts.joined(separator: " · ")
    }

    private func channelSummary(_ server: LimeChatServer) -> String {
        let count = server.autoJoinChannels.count + server.otherChannels.count
        var text = count == 1 ? "1 channel" : "\(count) channels"
        if !server.otherChannels.isEmpty {
            text += " (\(server.autoJoinChannels.count) join automatically)"
        }
        return text
    }

    // MARK: - 2. Security

    private var securityStep: some View {
        let insecure = rows.indices.filter { rows[$0].isChosen && !rows[$0].original.useTLS }
        return VStack(alignment: .leading, spacing: 12) {
            if insecure.isEmpty {
                Label("All chosen servers already use secure connections (TLS).", systemImage: "lock.fill")
                    .foregroundStyle(.green)
            } else {
                Text("These servers use an unencrypted connection. Anything you send, including your NickServ password, travels as plain text that others on the network could read.")
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(insecure, id: \.self) { index in
                    securityRow(index)
                }
            }
        }
    }

    @ViewBuilder
    private func securityRow(_ index: Int) -> some View {
        let row = rows[index]
        VStack(alignment: .leading, spacing: 4) {
            Label("\(row.original.name) — \(row.original.host):\(String(row.original.port))", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            if let port = row.secureUpgrade {
                Toggle("Use secure connection (port \(String(port)), TLS)", isOn: $rows[index].useSecure)
                    .padding(.leading, 24)
            } else {
                Text("Citron doesn't know whether this server supports TLS, so it's kept as it is. You can change it later in Server Properties (⌘U).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 24)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - 3. Passwords

    private var passwordsStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("LimeChat keeps most passwords in your Mac's Keychain. Citron can copy them for you — macOS will ask your permission for each one (click Allow; you may need your Mac login password). Or type them below.")
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Read Passwords from LimeChat…") { readKeychainPasswords() }
                if let keychainNote {
                    Text(keychainNote).font(.caption).foregroundStyle(.secondary)
                }
            }
            Form {
                ForEach(rows.indices.filter { rows[$0].isChosen }, id: \.self) { index in
                    passwordRow(index)
                }
            }
            .formStyle(.grouped)
            Text("Passwords are saved in your Keychain, never in a file. Leave a field empty if the nickname isn't registered.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func passwordRow(_ index: Int) -> some View {
        let row = rows[index]
        return Section("\(row.original.name) — \(row.original.nickname)") {
            SecureField("NickServ password", text: $rows[index].nicknamePassword)
                .onChange(of: rows[index].nicknamePassword) { _, value in
                    if value.isEmpty {
                        rows[index].passwordSource = .none
                    } else if rows[index].passwordSource == .none {
                        rows[index].passwordSource = .typed
                    }
                }
            Text(sourceText(row.passwordSource)).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func sourceText(_ source: PasswordSource) -> String {
        switch source {
        case .none: "No password yet"
        case .settingsFile: "Copied from LimeChat's settings"
        case .keychain: "Copied from LimeChat's Keychain entry"
        case .typed: "Typed here"
        }
    }

    /// Looks up each chosen server's LimeChat Keychain entries. Missing
    /// entries are skipped silently; macOS prompts for the ones that exist.
    private func readKeychainPasswords() {
        var found = 0
        var denied = 0
        for index in rows.indices where rows[index].isChosen {
            let accounts = LimeChatImport.keychainAccounts(clientID: rows[index].original.clientID)
            if rows[index].nicknamePassword.isEmpty {
                switch lookUp(accounts.nickname) {
                case .found(let password):
                    rows[index].nicknamePassword = password
                    rows[index].passwordSource = .keychain
                    found += 1
                case .denied: denied += 1
                case .notFound: break
                }
            }
            if rows[index].serverPassword.isEmpty, case .found(let password) = lookUp(accounts.server) {
                rows[index].serverPassword = password
                found += 1
            }
        }
        var note = found == 0 ? "No passwords found." : (found == 1 ? "1 password copied." : "\(found) passwords copied.")
        if denied > 0 { note += " \(denied) not allowed." }
        keychainNote = note
    }

    private func lookUp(_ accounts: [String]) -> Keychain.OtherAppResult {
        for service in LimeChatImport.keychainServices {
            for account in accounts {
                let result = Keychain.otherAppPassword(service: service, account: account)
                if result != .notFound { return result }
            }
        }
        return .notFound
    }

    // MARK: - 4. Review

    private var reviewStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isLimeChatRunning {
                Label("LimeChat is still running. Quit it before connecting, or the servers will say your nickname is already in use.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !limeChatEvents.isEmpty {
                Toggle(isOn: $copyEvents) {
                    Text("Also copy LimeChat's notification sounds (\(limeChatEvents.count) event\(limeChatEvents.count == 1 ? "" : "s"))")
                }
                .help("Settings → Notifications → Events gets the sounds you chose in LimeChat")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(chosen) { row in
                        reviewRow(row)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func reviewRow(_ row: Row) -> some View {
        let server = row.result
        return VStack(alignment: .leading, spacing: 3) {
            Text(server.name).fontWeight(.semibold)
            reviewLine(server.useTLS ? "lock.fill" : "lock.open",
                       "\(server.host):\(String(server.port)) — \(server.useTLS ? "secure (TLS)" : "not encrypted")",
                       warn: !server.useTLS)
            reviewLine("person", "Nickname \(server.nickname.isEmpty ? "(not set)" : server.nickname)", warn: server.nickname.isEmpty)
            reviewLine("key", server.nicknamePassword == nil ? "No NickServ password" : "NickServ password set", warn: false)
            reviewLine("number", channelSummary(server), warn: false)
            if server.autoConnect {
                reviewLine("bolt", "Connects when Citron starts", warn: false)
            }
        }
    }

    private func reviewLine(_ symbol: String, _ text: String, warn: Bool) -> some View {
        Label(text, systemImage: symbol)
            .font(.callout)
            .foregroundStyle(warn ? AnyShapeStyle(Color.orange) : AnyShapeStyle(HierarchicalShapeStyle.secondary))
    }

    private var isLimeChatRunning: Bool {
        LimeChatImport.keychainServices.contains {
            !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty
        }
    }

    // MARK: - Loading

    private func loadDefaultFile() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let file = LimeChatImport.preferenceFiles(home: home)
            .first { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
        guard let file else {
            problem = "Citron couldn't find LimeChat's settings on this Mac. If you have them somewhere else, choose the file (it's called net.limechat.LimeChat….plist)."
            return
        }
        load(file)
    }

    private func load(_ file: URL) {
        do {
            let data = try Data(contentsOf: file)
            limeChatEvents = LimeChatEventSettings.read(fromPropertyList: data)
            let servers = try LimeChatImport.servers(fromPropertyList: data)
            rows = servers.map { server in
                let added = model.hasServer(host: server.host, nickname: server.nickname)
                return Row(
                    original: server,
                    alreadyAdded: added,
                    isChosen: !added,
                    useSecure: true,
                    nicknamePassword: server.nicknamePassword ?? "",
                    serverPassword: server.serverPassword ?? "",
                    passwordSource: server.nicknamePassword == nil ? .none : .settingsFile
                )
            }
            problem = nil
            step = .servers
        } catch {
            rows = []
            problem = "That file isn't LimeChat's settings file."
        }
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.propertyList]
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Preferences")
        panel.message = "Choose LimeChat's settings file (net.limechat.LimeChat….plist)"
        if panel.runModal() == .OK, let url = panel.url {
            load(url)
        }
    }
}
