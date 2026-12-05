import SwiftUI

@main
struct CitronApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Citron", id: "main") {
            ContentView(model: model)
        }
        .defaultSize(width: 1100, height: 700)
        .commands {
            CitronCommands(model: model)
        }
    }
}
