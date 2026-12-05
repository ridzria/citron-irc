import AppKit
import IRCKit
import LogKit
import SessionKit
import SwiftUI

/// Where logs live and how many earlier lines to show on launch.
enum LogSettings {
    static let restoreCountKey = "logs.restoreCount"
    static let restoreChoices = [0, 100, 300, 1000]

    static var restoreCount: Int {
        UserDefaults.standard.object(forKey: restoreCountKey) as? Int ?? 300
    }

    static var folder: URL {
        (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory)
            .appendingPathComponent("Citron/Logs", isDirectory: true)
    }

    static var databaseURL: URL {
        folder.appendingPathComponent("citron-logs.sqlite")
    }

    static func openFolder() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }
}

/// The one log database for the whole app (main window and Settings share it).
enum AppLogStore {
    static let shared: LogStore? = try? LogStore(url: LogSettings.databaseURL)
}

/// Edit → Search All Logs… (⇧⌘F): search every server and conversation.
struct LogSearchView: View {
    let model: AppModel

    @State private var query = ""
    @State private var serverFilter: UUID?
    @State private var results: [LogEntry] = []
    @State private var selection: LogEntry.ID?
    @State private var context: [LogEntry] = []
    @State private var isSearching = false
    @State private var searched = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                TextField("Search messages and nicknames", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await search() } }
                Picker("In", selection: $serverFilter) {
                    Text("All servers").tag(UUID?.none)
                    ForEach(model.servers) { server in
                        Text(server.settings.displayName).tag(UUID?.some(server.id))
                    }
                }
                .frame(width: 200)
                Button("Search") { Task { await search() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(query.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(10)
            Divider()

            if model.logStore == nil {
                ContentUnavailableView("Logs aren't available", systemImage: "exclamationmark.triangle",
                                       description: Text("Citron couldn't open its log database."))
            } else {
                VSplitView {
                    Table(results, selection: $selection) {
                        TableColumn("Date") { entry in
                            Text(entry.date, format: .dateTime.year().month().day().hour().minute())
                                .monospacedDigit()
                        }
                        .width(min: 120, ideal: 140, max: 170)
                        TableColumn("Where") { entry in
                            Text("\(entry.bufferName) · \(serverName(entry.server))")
                                .lineLimit(1)
                        }
                        .width(min: 120, ideal: 170)
                        TableColumn("Who") { entry in
                            Text(entry.nick ?? "")
                                .fontWeight(.medium)
                                .foregroundStyle(NickColor.color(for: entry.nick ?? ""))
                        }
                        .width(min: 70, ideal: 100, max: 150)
                        TableColumn("Message") { entry in
                            Text(IRCFormatting.strip(entry.text)).lineLimit(1)
                        }
                    }
                    .contextMenu(forSelectionType: LogEntry.ID.self) { _ in
                        EmptyView()
                    } primaryAction: { ids in
                        if let id = ids.first, let entry = results.first(where: { $0.id == id }) {
                            showInConversation(entry)
                        }
                    }
                    .overlay {
                        if isSearching {
                            ProgressView()
                        } else if searched, results.isEmpty {
                            ContentUnavailableView.search(text: query)
                        } else if !searched {
                            ContentUnavailableView("Search your chat logs", systemImage: "text.magnifyingglass",
                                                   description: Text("Every channel and private conversation is saved on this Mac."))
                        }
                    }
                    .frame(minHeight: 200)

                    contextPane
                        .frame(minHeight: 140)
                }
            }
        }
        .frame(minWidth: 720, minHeight: 480)
        .navigationTitle("Search All Logs")
        .onChange(of: selection) { _, id in
            Task { await loadContext(for: id) }
        }
    }

    @ViewBuilder
    private var contextPane: some View {
        if context.isEmpty {
            Text("Select a result to see the conversation around it. Double-click to open it.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                List(context) { entry in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(entry.date, format: .dateTime.hour().minute())
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.tertiary)
                        if let nick = entry.nick, entry.kind == "message" || entry.kind == "action" || entry.kind == "notice" {
                            Text(nick).fontWeight(.semibold).foregroundStyle(NickColor.color(for: nick))
                        }
                        Text(IRCFormatting.strip(entry.text))
                            .foregroundStyle(entry.kind == "message" || entry.kind == "action" ? .primary : .secondary)
                            .textSelection(.enabled)
                    }
                    .listRowBackground(entry.id == selection ? Color.accentColor.opacity(0.18) : Color.clear)
                    .id(entry.id)
                }
                .onAppear { if let selection { proxy.scrollTo(selection, anchor: .center) } }
                .onChange(of: context) { _, _ in if let selection { proxy.scrollTo(selection, anchor: .center) } }
            }
        }
    }

    private func search() async {
        guard let store = model.logStore else { return }
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        isSearching = true
        results = await store.search(text, server: serverFilter?.uuidString, limit: 500)
        isSearching = false
        searched = true
        selection = nil
        context = []
    }

    private func loadContext(for id: LogEntry.ID?) async {
        guard let id, let store = model.logStore else {
            context = []
            return
        }
        context = await store.context(around: id, before: 15, after: 15)
    }

    private func serverName(_ server: String) -> String {
        model.servers.first { $0.id.uuidString == server }?.settings.displayName ?? "Removed server"
    }

    /// Opens the conversation in the main window (opening a private chat if needed).
    private func showInConversation(_ entry: LogEntry) {
        guard let server = model.servers.first(where: { $0.id.uuidString == entry.server }) else { return }
        if server.state.buffer(id: entry.buffer) == nil, !server.state.isChannelName(entry.bufferName) {
            server.execute("/query \(entry.bufferName)", in: NetworkState.serverBufferID)
        }
        if server.state.buffer(id: entry.buffer) != nil {
            model.selection = BufferRef(serverID: server.id, bufferID: entry.buffer)
            NSApplication.shared.windows
                .first { $0.identifier?.rawValue.hasPrefix("main") == true }?
                .makeKeyAndOrderFront(nil)
        }
    }
}
