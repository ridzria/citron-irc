import SwiftUI
import SessionKit

/// Main window: buffers in the sidebar, the selected buffer in the middle,
/// channel members in the inspector on the right.
struct ContentView: View {
    @Bindable var model: ChatModel

    var body: some View {
        NavigationSplitView {
            List(selection: $model.selectedBufferID) {
                Section(model.state.networkName) {
                    ForEach(model.state.sortedBuffers) { buffer in
                        BufferRow(buffer: buffer)
                            .tag(buffer.id as String?)
                            .contextMenu {
                                if buffer.kind != .server {
                                    Button(buffer.kind == .channel ? "Leave and Close" : "Close") {
                                        model.selectedBufferID = buffer.id
                                        model.closeSelectedBuffer()
                                    }
                                }
                            }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 210)
        } detail: {
            if let buffer = model.selectedBuffer {
                BufferView(buffer: buffer, model: model)
                    .id(buffer.id)
                    .navigationTitle(buffer.name)
                    .navigationSubtitle(model.status)
                    .inspector(isPresented: $model.isShowingMembers) {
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
                    Button(model.isReconnecting ? "Cancel Reconnecting" : "Disconnect", systemImage: "bolt.slash") {
                        model.disconnect()
                    }
                } else {
                    Button("Connect", systemImage: "bolt") { model.connect() }
                }
                Button("Server Properties", systemImage: "gearshape") { model.isShowingSettings = true }
                Button("Members", systemImage: "person.2") { model.isShowingMembers.toggle() }
            }
        }
        .sheet(isPresented: $model.isShowingSettings) {
            ServerSettingsView(settings: model.settings) { updated, connectNow in
                model.applySettings(updated, connectNow: connectNow)
            } onCancel: {
                model.isShowingSettings = false
            }
        }
        .sheet(item: $model.prompt) { prompt in
            PromptView(prompt: prompt, model: model)
        }
        .onAppear {
            if !model.settings.isComplete {
                model.isShowingSettings = true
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

/// One-field sheet for Nickname…, Join Channel… and Topic… (LimeChat style).
private struct PromptView: View {
    let prompt: ChatModel.Prompt
    let model: ChatModel
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            TextField(placeholder, text: $text)
                .textFieldStyle(.roundedBorder)
                .frame(width: 320)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { model.prompt = nil }
                    .keyboardShortcut(.cancelAction)
                Button(actionTitle, action: commit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty && prompt != .topic)
            }
        }
        .padding(20)
        .onAppear {
            switch prompt {
            case .nickname: text = model.state.nickname
            case .topic: text = model.selectedBuffer?.topic ?? ""
            case .join: text = "#"
            }
        }
    }

    private var title: String {
        switch prompt {
        case .nickname: "Change Nickname"
        case .join: "Join Channel"
        case .topic: "Change Topic of \(model.selectedBuffer?.name ?? "")"
        }
    }

    private var placeholder: String {
        switch prompt {
        case .nickname: "New nickname"
        case .join: "#channel (several: #a,#b)"
        case .topic: "New topic"
        }
    }

    private var actionTitle: String {
        switch prompt {
        case .nickname: "Change"
        case .join: "Join"
        case .topic: "Set Topic"
        }
    }

    private func commit() {
        switch prompt {
        case .nickname: model.changeNickname(to: text)
        case .join: model.join(text)
        case .topic: model.setTopic(text)
        }
        model.prompt = nil
    }
}
