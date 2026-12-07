import AppKit
import SessionKit
import SwiftUI
import UniformTypeIdentifiers

/// Server → Import from LimeChat…: lists LimeChat's servers and copies the
/// chosen ones into Citron. Nothing is changed in LimeChat.
struct LimeChatImportView: View {
    let model: AppModel

    private struct Row: Identifiable {
        let id = UUID()
        let server: LimeChatServer
        let alreadyAdded: Bool
        var isChosen: Bool
    }

    @State private var rows: [Row] = []
    @State private var sourceFile: URL?
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Import from LimeChat")
                .font(.headline)

            if let problem {
                Text(problem)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if rows.isEmpty {
                Text("LimeChat has no servers to import.")
                    .foregroundStyle(.secondary)
            } else {
                Text("Choose the servers to copy into Citron. LimeChat itself isn't changed.")
                    .foregroundStyle(.secondary)
                List {
                    ForEach($rows) { $row in
                        Toggle(isOn: $row.isChosen) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.server.name).fontWeight(.medium)
                                Text(details(row))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .frame(minHeight: 160)
                Text("Servers aren't connected now (LimeChat may still be using your nickname). Servers set to connect at startup will connect next time you open Citron, or choose Server → Connect.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Button("Choose File…") { chooseFile() }
                Spacer()
                Button("Cancel", role: .cancel) { model.isShowingLimeChatImport = false }
                    .keyboardShortcut(.cancelAction)
                Button("Import") {
                    model.importLimeChatServers(rows.filter(\.isChosen).map(\.server))
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!rows.contains(where: \.isChosen))
            }
        }
        .padding(20)
        .frame(width: 480)
        .onAppear(perform: loadDefaultFile)
    }

    private func details(_ row: Row) -> String {
        let server = row.server
        var parts = ["\(server.host):\(server.port)\(server.useTLS ? " (TLS)" : "")"]
        if !server.nickname.isEmpty { parts.append(server.nickname) }
        let count = server.autoJoinChannels.count + server.otherChannels.count
        var channels = count == 1 ? "1 channel" : "\(count) channels"
        if !server.otherChannels.isEmpty {
            channels += " (\(server.autoJoinChannels.count) join automatically)"
        }
        parts.append(channels)
        if server.autoConnect { parts.append("connects at startup") }
        if row.alreadyAdded { parts.append("already in Citron") }
        return parts.joined(separator: " · ")
    }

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
        sourceFile = file
        do {
            let data = try Data(contentsOf: file)
            let servers = try LimeChatImport.servers(fromPropertyList: data)
            rows = servers.map { server in
                let added = model.hasServer(host: server.host, nickname: server.nickname)
                return Row(server: server, alreadyAdded: added, isChosen: !added)
            }
            problem = nil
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
