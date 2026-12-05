import AppKit
import Foundation
import IRCKit
import SessionKit
import SwiftUI

/// A channel row in the Channel List window (topic already cleaned up).
struct ChannelListRow: Identifiable, Hashable {
    let name: String
    let userCount: Int
    let topic: String
    /// Lowercased name + topic, for fast searching.
    let searchText: String
    var id: String { name }

    init(_ listing: ChannelListing) {
        name = listing.name
        userCount = listing.userCount
        topic = IRCFormatting.strip(listing.topic)
        searchText = (listing.name + " " + topic).lowercased()
    }
}

/// A downloaded channel list, saved per server like mIRC does.
struct SavedChannelList: Codable, Sendable {
    let date: Date
    let channels: [ChannelListing]
}

/// Saved channel lists in ~/Library/Application Support/Citron/ChannelLists/.
enum ChannelListStore {
    private static var folder: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Citron/ChannelLists", isDirectory: true)
    }

    static func load(serverID: UUID) -> SavedChannelList? {
        guard let url = folder?.appendingPathComponent("\(serverID.uuidString).json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SavedChannelList.self, from: data)
    }

    static func save(_ list: SavedChannelList, serverID: UUID) {
        guard let folder else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(list) {
            try? data.write(to: folder.appendingPathComponent("\(serverID.uuidString).json"), options: .atomic)
        }
    }

    static func delete(serverID: UUID) {
        guard let url = folder?.appendingPathComponent("\(serverID.uuidString).json") else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

/// Server → Channel List… (⌘L): download, search, sort and join channels.
struct ChannelListView: View {
    let model: AppModel
    let serverID: UUID?

    @State private var search = ""
    @State private var minimumUsers = 0
    @State private var sortOrder = [KeyPathComparator(\ChannelListRow.userCount, order: .reverse)]
    @State private var selection = Set<String>()

    private var server: ServerConnection? {
        model.servers.first { $0.id == serverID }
    }

    var body: some View {
        NavigationStack {
            if let server {
                content(server)
                    .navigationTitle("Channel List — \(server.settings.displayName)")
                    .onAppear {
                        server.loadSavedChannelList()
                        if server.channelListRows.isEmpty, server.isConnected, !server.channelListProgress.isLoading {
                            server.requestChannelList()
                        }
                    }
            } else {
                ContentUnavailableView("Server not found", systemImage: "server.rack")
            }
        }
    }

    private func content(_ server: ServerConnection) -> some View {
        let rows = filteredRows(server)
        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                status(server)
                Spacer()
                Text("Min users")
                    .foregroundStyle(.secondary)
                TextField("0", value: $minimumUsers, format: .number)
                    .frame(width: 60)
                    .textFieldStyle(.roundedBorder)
                Button(server.channelListRows.isEmpty ? "Download" : "Refresh") {
                    server.requestChannelList()
                }
                .disabled(!server.isConnected || server.channelListProgress.isLoading)
                Button("Join") { join(selection, on: server) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(selection.isEmpty || !server.isConnected)
            }
            .padding(10)
            Divider()
            Table(rows, selection: $selection, sortOrder: $sortOrder) {
                TableColumn("Channel", value: \.name) { row in
                    Text(row.name).fontWeight(.medium)
                        .doubleClickToJoin { join([row.name], on: server) }
                }
                .width(min: 120, ideal: 180)
                TableColumn("Users", value: \.userCount) { row in
                    Text(row.userCount, format: .number).monospacedDigit()
                        .doubleClickToJoin { join([row.name], on: server) }
                }
                .width(min: 50, ideal: 70, max: 90)
                TableColumn("Topic", value: \.topic) { row in
                    Text(row.topic)
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                        .help(row.topic)
                        .doubleClickToJoin { join([row.name], on: server) }
                }
            }
            .contextMenu(forSelectionType: String.self) { names in
                Button("Join") { join(names, on: server) }
                    .disabled(!server.isConnected)
                Button("Copy Channel Name") { copy(names.sorted().joined(separator: " ")) }
                Button("Copy Topic") {
                    copy(server.channelListRows.filter { names.contains($0.name) }.map(\.topic).joined(separator: "\n"))
                }
            } primaryAction: { names in
                join(names, on: server)
            }
            .overlay {
                if rows.isEmpty, !server.channelListProgress.isLoading {
                    ContentUnavailableView(
                        server.channelListRows.isEmpty ? "No channel list yet" : "No matching channels",
                        systemImage: "magnifyingglass",
                        description: Text(server.channelListRows.isEmpty
                            ? (server.isConnected ? "Click Download to get the list from the server." : "Connect to the server first.")
                            : "Try a different search or a lower minimum.")
                    )
                }
            }
        }
        .searchable(text: $search, placement: .toolbar, prompt: "Search channels and topics")
    }

    @ViewBuilder
    private func status(_ server: ServerConnection) -> some View {
        let progress = server.channelListProgress
        if progress.isLoading {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Downloading… \(progress.receivedCount.formatted()) channels")
            }
        } else if let date = server.channelListDate {
            Text("\(server.channelListRows.count.formatted()) channels · downloaded \(date.formatted(.relative(presentation: .named)))")
                .foregroundStyle(.secondary)
        } else {
            Text("Not downloaded yet").foregroundStyle(.secondary)
        }
    }

    private func filteredRows(_ server: ServerConnection) -> [ChannelListRow] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        return server.channelListRows
            .filter { $0.userCount >= minimumUsers && (query.isEmpty || $0.searchText.contains(query)) }
            .sorted(using: sortOrder)
    }

    private func join(_ names: Set<String>, on server: ServerConnection) {
        guard !names.isEmpty else { return }
        server.execute("/join \(names.sorted().joined(separator: ","))", in: NetworkState.serverBufferID)
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

private extension View {
    /// Double-click a cell to join. The table's own primary action didn't fire
    /// reliably, so each cell also listens; single clicks still select rows.
    func doubleClickToJoin(_ action: @escaping () -> Void) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .simultaneousGesture(TapGesture(count: 2).onEnded(action))
    }
}
