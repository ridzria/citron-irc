import SwiftUI
import SessionKit

/// Main window: buffers in the sidebar, the selected buffer in the middle,
/// channel members in the inspector on the right.
struct ContentView: View {
    @State private var model = ChatModel()
    @State private var showMembers = true
    @State private var showSettings = false

    var body: some View {
        NavigationSplitView {
            List(selection: $model.selectedBufferID) {
                Section(model.state.networkName) {
                    ForEach(model.state.sortedBuffers) { buffer in
                        BufferRow(buffer: buffer)
                            .tag(buffer.id as String?)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 210)
        } detail: {
            if let buffer = model.selectedBuffer {
                BufferView(buffer: buffer, nickname: model.state.nickname) { input in
                    model.submit(input)
                }
                .id(buffer.id)
                .navigationTitle(buffer.name)
                .navigationSubtitle(model.status)
                .inspector(isPresented: $showMembers) {
                    MemberListView(members: model.state.sortedMembers(in: buffer.id), isChannel: buffer.kind == .channel)
                        .inspectorColumnWidth(min: 140, ideal: 180, max: 280)
                }
            } else {
                ContentUnavailableView("No conversation selected", systemImage: "bubble.left.and.bubble.right")
            }
        }
        .toolbar {
            ToolbarItemGroup {
                if model.isRunning {
                    Button("Disconnect", systemImage: "bolt.slash") { model.disconnect() }
                } else {
                    Button("Connect", systemImage: "bolt") {
                        if model.settings.isComplete {
                            model.connect()
                        } else {
                            showSettings = true
                        }
                    }
                }
                Button("Server Settings", systemImage: "gearshape") { showSettings = true }
                Button("Members", systemImage: "person.2") { showMembers.toggle() }
            }
        }
        .sheet(isPresented: $showSettings) {
            ServerSettingsView(settings: model.settings) { updated, connectNow in
                model.settings = updated
                showSettings = false
                if connectNow, !model.isRunning {
                    model.connect()
                }
            } onCancel: {
                showSettings = false
            }
        }
        .onAppear {
            if !model.settings.isComplete {
                showSettings = true
            }
        }
    }
}

private struct BufferRow: View {
    let buffer: ChatBuffer

    var body: some View {
        Label {
            Text(buffer.name)
                .foregroundStyle(isInactive ? .secondary : .primary)
                .fontWeight(buffer.highlightCount > 0 ? .semibold : .regular)
        } icon: {
            Image(systemName: icon)
        }
        .badge(buffer.unreadCount)
    }

    private var icon: String {
        switch buffer.kind {
        case .server: "server.rack"
        case .channel: "number"
        case .query: "person"
        }
    }

    private var isInactive: Bool {
        buffer.kind == .channel && !buffer.isJoined
    }
}

#Preview {
    ContentView()
}
