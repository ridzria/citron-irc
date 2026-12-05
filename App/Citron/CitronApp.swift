import SwiftUI

@main
struct CitronApp: App {
    @State private var model = ChatModel()

    var body: some Scene {
        Window("Citron", id: "main") {
            ContentView(model: model)
        }
        .defaultSize(width: 1000, height: 650)
        .commands {
            CitronCommands(model: model)
        }
    }
}
