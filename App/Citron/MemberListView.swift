import AppKit
import SessionKit
import SwiftUI

/// Channel members, operators first. Uses an AppKit table so channels with
/// thousands of members (e.g. #linux) only create rows for what's on screen.
struct MemberListView: View, Equatable {
    let members: [ChatMember]
    /// `ChatBuffer.membersVersion`: the list is only redrawn when it changes.
    let version: Int
    /// Which channel this is (the table scrolls to the top when it changes).
    let bufferKey: BufferRef

    nonisolated static func == (lhs: MemberListView, rhs: MemberListView) -> Bool {
        lhs.version == rhs.version && lhs.bufferKey == rhs.bufferKey && lhs.members.count == rhs.members.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(members.count.formatted()) \(members.count == 1 ? "member" : "members")")
                .font(.headline)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            Divider()
            MemberTableView(members: members, version: version, bufferKey: bufferKey)
        }
    }
}

private struct MemberTableView: NSViewRepresentable {
    let members: [ChatMember]
    let version: Int
    let bufferKey: BufferRef

    func makeNSView(context: Context) -> NSScrollView {
        let table = NSTableView()
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("member"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 20
        table.intercellSpacing = NSSize(width: 0, height: 0)
        table.backgroundColor = .clear
        table.style = .plain
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.dataSource = context.coordinator
        table.delegate = context.coordinator

        let scrollView = NSScrollView()
        scrollView.documentView = table
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false

        context.coordinator.table = table
        context.coordinator.apply(members, version: version, key: bufferKey)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.apply(members, version: version, key: bufferKey)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        weak var table: NSTableView?
        private var members: [ChatMember] = []
        private var version = -1
        private var key: BufferRef?
        private static let cellID = NSUserInterfaceItemIdentifier("memberCell")

        func apply(_ members: [ChatMember], version: Int, key: BufferRef) {
            guard version != self.version || key != self.key || members.count != self.members.count else { return }
            let channelChanged = key != self.key
            self.members = members
            self.version = version
            self.key = key
            table?.reloadData()
            if channelChanged {
                table?.scrollRowToVisible(0)
            }
        }

        func numberOfRows(in tableView: NSTableView) -> Int {
            members.count
        }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            let cell = tableView.makeView(withIdentifier: Self.cellID, owner: nil) as? NSTableCellView ?? makeCell()
            let member = members[row]
            let text = NSMutableAttributedString(
                string: (member.prefix.first.map(String.init) ?? " ") + " ",
                attributes: [
                    .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular),
                    .foregroundColor: NSColor.secondaryLabelColor,
                ]
            )
            text.append(NSAttributedString(string: member.nick, attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
                .foregroundColor: NSColor(NickColor.color(for: member.nick)),
            ]))
            cell.textField?.attributedStringValue = text
            return cell
        }

        private func makeCell() -> NSTableCellView {
            let cell = NSTableCellView()
            cell.identifier = Self.cellID
            let label = NSTextField(labelWithString: "")
            label.lineBreakMode = .byTruncatingTail
            label.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(label)
            cell.textField = label
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 10),
                label.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -6),
                label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
            return cell
        }
    }
}
