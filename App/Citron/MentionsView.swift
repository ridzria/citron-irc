import SwiftUI

/// View → Mentions (⇧⌘M): every mention and private message from all
/// servers since Citron started, newest first. Double-click to go there.
struct MentionsView: View {
    let model: AppModel
    @State private var selection: Mention.ID?
    @State private var search = ""

    private var shown: [Mention] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return model.mentions }
        return model.mentions.filter {
            $0.text.localizedCaseInsensitiveContains(query) || $0.nick.localizedCaseInsensitiveContains(query)
                || $0.bufferName.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        Table(shown, selection: $selection) {
            TableColumn("Time") { mention in
                Text(mention.date, format: .dateTime.hour().minute())
                    .foregroundStyle(.secondary)
            }
            .width(min: 50, ideal: 60, max: 80)
            TableColumn("Where") { mention in
                Text(mention.isPrivate ? "\(mention.nick) · \(mention.serverName)" : "\(mention.bufferName) · \(mention.serverName)")
                    .lineLimit(1)
            }
            .width(min: 120, ideal: 180)
            TableColumn("From") { mention in
                Text(mention.nick).fontWeight(.medium).lineLimit(1)
            }
            .width(min: 70, ideal: 100)
            TableColumn("Message") { mention in
                Text(mention.text).lineLimit(2)
            }
        }
        .alternatingRowBackgrounds(.disabled)
        .contextMenu(forSelectionType: Mention.ID.self) { _ in
        } primaryAction: { ids in
            if let id = ids.first, let mention = model.mentions.first(where: { $0.id == id }) {
                model.showMention(mention)
            }
        }
        .overlay {
            if shown.isEmpty {
                ContentUnavailableView(
                    search.isEmpty ? "No mentions yet" : "No matches",
                    systemImage: "at",
                    description: Text(search.isEmpty ? "Messages that mention you, contain a highlight word, or are sent to you privately appear here." : "")
                )
            }
        }
        .searchable(text: $search, prompt: "Filter")
        .toolbar {
            Button("Clear", systemImage: "trash") { model.clearMentions() }
                .disabled(model.mentions.isEmpty)
                .help("Clear the list")
        }
        .navigationTitle("Mentions")
    }
}
