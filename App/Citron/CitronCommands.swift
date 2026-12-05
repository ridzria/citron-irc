import SwiftUI

/// Menu bar, laid out like LimeChat's Server and Channel menus.
struct CitronCommands: Commands {
    let model: ChatModel

    var body: some Commands {
        // One window per app for now (multiple networks come later),
        // which also frees ⌘N for Nickname… as in LimeChat.
        CommandGroup(replacing: .newItem) {}

        CommandMenu("Server") {
            Button("Connect") { model.connect() }
                .disabled(model.isRunning)
            Button("Disconnect") { model.disconnect() }
                .disabled(!model.isRunning || model.isReconnecting)
            Button("Cancel Reconnecting") { model.disconnect() }
                .disabled(!model.isReconnecting)
            Divider()
            Button("Nickname…") { model.prompt = .nickname }
                .keyboardShortcut("n", modifiers: .command)
            Divider()
            Button("Channel List") { model.requestChannelList() }
                .disabled(!model.isRunning || model.isReconnecting)
            Divider()
            Button("Server Properties…") { model.isShowingSettings = true }
                .keyboardShortcut("u", modifiers: .command)
        }

        CommandMenu("Channel") {
            Button("Join Channel…") { model.prompt = .join }
                .keyboardShortcut("j", modifiers: .command)
                .disabled(!model.isRunning || model.isReconnecting)
            Button("Leave Channel") { model.leaveSelectedChannel() }
                .disabled(!model.isInChannel)
            Button("Topic…") { model.prompt = .topic }
                .disabled(!model.isInChannel)
            Divider()
            Button("Clear Window") { model.clearSelectedBuffer() }
                .keyboardShortcut("k", modifiers: [.command, .shift])
            Button("Close Window") { model.closeSelectedBuffer() }
                .disabled(model.selectedBuffer?.kind == .server || model.selectedBuffer == nil)
            Divider()
            Button(model.isShowingMembers ? "Hide Members" : "Show Members") { model.isShowingMembers.toggle() }
                .keyboardShortcut("m", modifiers: [.command, .option])
        }
    }
}
