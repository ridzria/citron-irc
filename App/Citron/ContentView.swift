import SwiftUI
import IRCKit

/// Placeholder shell: a sidebar of channels and a message list.
/// The sample lines are parsed with IRCKit to prove the package is wired in.
struct ContentView: View {
    @State private var selection: String? = "#citron"

    private let channels = ["#citron", "#swift", "#macdev"]

    private let sample: [IRCMessage] = [
        ":alice!alice@example.org PRIVMSG #citron :Hello from IRCKit 🍋",
        "@time=2026-12-02T04:40:00.000Z :bob!bob@example.org PRIVMSG #citron :IRCv3 tags parse too",
        ":carol!carol@example.org PRIVMSG #citron :LimeChat → Citron",
    ].compactMap { try? IRCMessage(parsing: $0) }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("Libera.Chat") {
                    ForEach(channels, id: \.self) { channel in
                        Label(channel, systemImage: "number")
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 220)
        } detail: {
            List(sample, id: \.self) { message in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(message.source?.nick ?? "server")
                        .bold()
                        .foregroundStyle(.tint)
                    Text(message.params.last ?? "")
                        .textSelection(.enabled)
                }
            }
            .navigationTitle(selection ?? "Citron")
        }
    }
}

#Preview {
    ContentView()
}
