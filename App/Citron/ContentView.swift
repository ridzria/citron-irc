import SwiftUI

/// Development console: connect to Libera.Chat and watch the raw session.
struct ContentView: View {
    @State private var model = ConnectionModel()
    @State private var input = ""

    var body: some View {
        NavigationSplitView {
            List {
                Section("Libera.Chat") {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("Server", systemImage: "server.rack")
                        Text(model.status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 220)
        } detail: {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    List(model.lines) { line in
                        Text(line.text)
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(line.kind.color)
                            .textSelection(.enabled)
                            .id(line.id)
                    }
                    .onChange(of: model.lines.last?.id) { _, lastID in
                        if let lastID {
                            proxy.scrollTo(lastID, anchor: .bottom)
                        }
                    }
                }
                Divider()
                TextField("Type a command, e.g. /join #citron-test", text: $input)
                    .textFieldStyle(.plain)
                    .font(.system(.body, design: .monospaced))
                    .padding(10)
                    .disabled(!model.isRunning)
                    .onSubmit {
                        model.sendRaw(input)
                        input = ""
                    }
            }
            .navigationTitle("Libera.Chat")
            .toolbar {
                ToolbarItem {
                    if model.isRunning {
                        Button("Disconnect", systemImage: "bolt.slash") { model.disconnect() }
                    } else {
                        Button("Connect", systemImage: "bolt") { model.connect() }
                    }
                }
            }
        }
    }
}

private extension ConnectionModel.LogLine.Kind {
    var color: Color {
        switch self {
        case .incoming: .primary
        case .outgoing: .blue
        case .status: .green
        case .error: .red
        }
    }
}

#Preview {
    ContentView()
}
