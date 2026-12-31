import AppKit

/// "Ask before quitting while connected" (Settings → General). On by default.
enum QuitSettings {
    static let confirmKey = "quit.confirmWhileConnected"

    static var confirm: Bool {
        get { UserDefaults.standard.object(forKey: confirmKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: confirmKey) }
    }
}

/// Quitting: asks first while connected (like LimeChat), then disconnects
/// every server so the quit message is sent before Citron closes.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Start Sparkle (scheduled update checks) once the app is running.
        _ = Updater.shared
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model = AppModel.current else { return .terminateNow }
        // Keep unread counts for the next launch (updates relaunch Citron too).
        model.saveUnreadCounts()
        let connected = model.servers.filter(\.isConnected).count

        if connected > 0, QuitSettings.confirm {
            let alert = NSAlert()
            alert.messageText = "Quit Citron?"
            alert.informativeText = connected == 1
                ? "You're connected to 1 server. Quitting disconnects it."
                : "You're connected to \(connected) servers. Quitting disconnects them."
            alert.addButton(withTitle: "Quit")
            alert.addButton(withTitle: "Cancel")
            alert.showsSuppressionButton = true
            alert.suppressionButton?.title = "Don't ask again"
            let answer = alert.runModal()
            guard answer == .alertFirstButtonReturn else { return .terminateCancel }
            if alert.suppressionButton?.state == .on {
                QuitSettings.confirm = false
            }
        }

        guard model.servers.contains(where: \.isRunning) else { return .terminateNow }
        model.disconnectAll()
        // Give the QUIT messages a moment to reach the servers.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
