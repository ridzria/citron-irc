import AppKit
import SwiftUI

/// Menu bar, laid out like LimeChat's Server and Channel menus.
/// Server items act on the server selected in the sidebar.
struct CitronCommands: Commands {
    let model: AppModel

    var body: some Commands {
        // One main window; ⌘N is Nickname… as in LimeChat.
        CommandGroup(replacing: .newItem) {}

        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { Updater.shared.checkForUpdates() }
        }

        CommandGroup(replacing: .help) {
            Button("Citron Help") { model.showHelp() }
                .keyboardShortcut("?", modifiers: .command)
            Button("Keyboard Shortcuts") { model.showHelp("shortcuts.html") }
            Button("Coming from LimeChat") { model.showHelp("limechat.html") }
            Divider()
            Button("What's New") { model.showWhatsNew() }
            Button("Report a Bug…") { model.reportBug() }
            Divider()
            Button("Citron Website") { NSWorkspace.shared.open(AppModel.websiteURL) }
            Button("Join #citron on Libera.Chat") { model.joinSupportChannel() }
            Button("Support Citron…") { NSWorkspace.shared.open(AppModel.supportURL) }
        }

        CommandGroup(replacing: .importExport) {
            Button("Import from LimeChat…") { model.isShowingLimeChatImport = true }
            Divider()
            Button("Export Settings…") { SettingsBackupUI.exportSettings(model: model) }
            Button("Import Settings…") { SettingsBackupUI.importSettings(model: model) }
        }

        // Find always searches the message log, even while you're typing.
        CommandGroup(before: .toolbar) {
            Button("Make Text Bigger") { AppearanceStore.shared.adjustFontSize(by: 1) }
                .keyboardShortcut("+", modifiers: .command)
            Button("Make Text Smaller") { AppearanceStore.shared.adjustFontSize(by: -1) }
                .keyboardShortcut("-", modifiers: .command)
            Button("Actual Size") { AppearanceStore.shared.fontSize = nil }
                .keyboardShortcut("0", modifiers: .command)
            Divider()
            Button("Mark Scrollback") { model.markScrollback() }
                .keyboardShortcut("l", modifiers: .command)
                .disabled(model.selectedBuffer == nil)
            Button("Clear Mark") { model.clearMark() }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(!model.hasMark)
            Button("Go To Mark") { model.goToMark() }
                .keyboardShortcut("l", modifiers: [.command, .option])
                .disabled(!model.hasMark)
            Divider()
            Button("Mentions") { model.mentionsRequested = true }
                .keyboardShortcut("m", modifiers: [.command, .shift])
            Button("Mark All as Read") { model.markAllAsRead() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            Divider()
        }

        CommandGroup(replacing: .textEditing) {
            Button("Find…") { model.find(.showFindInterface) }
                .keyboardShortcut("f", modifiers: .command)
            Button("Find Next") { model.find(.nextMatch) }
                .keyboardShortcut("g", modifiers: .command)
            Button("Find Previous") { model.find(.previousMatch) }
                .keyboardShortcut("g", modifiers: [.command, .shift])
            Button("Paste Dialog…") { model.showPasteDialog() }
                .keyboardShortcut("v", modifiers: [.command, .shift])
                .disabled(!model.canSend || model.selectedBuffer?.kind == .server)
            Divider()
            Button("Search All Logs…") { model.logSearchRequested = true }
                .keyboardShortcut("f", modifiers: [.command, .shift])
            Button("Open Logs Folder") { LogSettings.openFolder() }
        }

        CommandMenu("Server") {
            let server = model.selectedServer
            Button("Connect") { model.connectSelected() }
                .disabled(server == nil || server?.isRunning == true)
            Button("Disconnect") { model.disconnectSelected() }
                .disabled(server?.isRunning != true || server?.isReconnecting == true)
            Button("Cancel Reconnecting") { model.disconnectSelected() }
                .disabled(server?.isReconnecting != true)
            Divider()
            Button("Nickname…") { model.prompt = .nickname }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(server == nil)
            Divider()
            Button("Channel List…") { model.requestChannelList() }
                .keyboardShortcut("j", modifiers: [.command, .shift])
                .disabled(server == nil)
            Divider()
            Button("Add Server…") { model.addServer() }
            Button("Import from LimeChat…") { model.isShowingLimeChatImport = true }
            Button("Copy Server") { model.copySelectedServer() }
                .disabled(server == nil)
            Button("Delete Server…") { model.serverPendingDeletion = server }
                .disabled(server == nil)
            Divider()
            Button("Server Properties…") { model.editSelectedServer() }
                .keyboardShortcut("u", modifiers: .command)
                .disabled(server == nil)
        }

        CommandMenu("Channel") {
            Button("Join Channel…") { model.prompt = .join }
                .keyboardShortcut("j", modifiers: .command)
                .disabled(!model.canSend)
            Button("Leave Channel") { model.leaveSelectedChannel() }
                .disabled(!model.isInChannel)
            Button("Topic…") { model.prompt = .topic }
                .disabled(!model.isInChannel)
            Button("Mode…") { model.isShowingModeEditor = true }
                .keyboardShortcut("o", modifiers: .command)
                .disabled(!model.isInChannel)
            Divider()
            Button("Add Channel…") { model.addChannel() }
                .disabled(model.selectedServer == nil)
            Button("Delete Channel…") { model.confirmDeleteSelectedChannel() }
                .disabled(model.selectedBuffer?.kind != .channel)
            Button("Channel Properties…") { model.editSelectedChannel() }
                .keyboardShortcut("i", modifiers: .command)
                .disabled(model.selectedBuffer?.kind != .channel)
            Divider()
            Button("Clear Window") { model.clearSelectedBuffer() }
                .keyboardShortcut("k", modifiers: [.command, .shift])
            Button("Close Window") { model.closeSelectedBuffer() }
                .disabled(model.selectedBuffer == nil || model.selectedBuffer?.kind == .server)
            Divider()
            Button(model.isShowingMembers ? "Hide Members" : "Show Members") { model.isShowingMembers.toggle() }
                .keyboardShortcut("m", modifiers: [.command, .option])
                .disabled(model.selectedBuffer?.kind != .channel)
        }
    }
}
