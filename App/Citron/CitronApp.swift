import SwiftUI

@main
struct CitronApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("Citron", id: "main") {
            ContentView(model: model)
        }
        .defaultSize(width: 1100, height: 700)
        .commands {
            CitronCommands(model: model)
        }

        Settings {
            SettingsView()
        }

        Window("Citron Help", id: "help") {
            HelpView(model: model)
        }
        .defaultSize(width: 900, height: 640)

        Window("Mentions", id: "mentions") {
            MentionsView(model: model)
        }
        .defaultSize(width: 720, height: 480)

        Window("Search All Logs", id: "log-search") {
            LogSearchView(model: model)
        }
        .defaultSize(width: 900, height: 620)

        WindowGroup("Channel List", id: "channel-list", for: UUID.self) { $serverID in
            ChannelListView(model: model, serverID: serverID)
        }
        .defaultSize(width: 820, height: 560)
    }
}
