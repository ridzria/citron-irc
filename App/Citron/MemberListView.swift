import SwiftUI
import SessionKit

/// Channel members, operators first.
struct MemberListView: View, Equatable {
    let members: [ChatMember]
    /// `ChatBuffer.membersVersion`: the list is only redrawn when it changes.
    let version: Int
    let isChannel: Bool

    nonisolated static func == (lhs: MemberListView, rhs: MemberListView) -> Bool {
        lhs.version == rhs.version
            && lhs.isChannel == rhs.isChannel
            && lhs.members.count == rhs.members.count
            && lhs.members.first == rhs.members.first
    }

    var body: some View {
        if isChannel {
            List {
                Section("\(members.count) \(members.count == 1 ? "member" : "members")") {
                    ForEach(members) { member in
                        HStack(spacing: 4) {
                            Text(member.prefix.first.map(String.init) ?? " ")
                                .font(.callout.monospaced())
                                .foregroundStyle(.secondary)
                                .frame(width: 12)
                            Text(member.nick)
                                .foregroundStyle(NickColor.color(for: member.nick))
                        }
                    }
                }
            }
        } else {
            ContentUnavailableView("No members", systemImage: "person.2", description: Text("Members are shown for channels."))
        }
    }
}
