import AppKit
import SessionKit
import SwiftUI

/// Things you can do to a member from the member list (double-click or right-click).
enum MemberAction: Int, CaseIterable {
    case query, whois, copy, insert
    case ctcpVersion, ctcpPing, ctcpTime
    case op, deop, voice, devoice, kick, ban, kickban
    case ignore, unignore

    var title: String {
        switch self {
        case .query: "Open Conversation"
        case .whois: "Whois"
        case .copy: "Copy Nickname"
        case .insert: "Insert Name into Message"
        case .ctcpVersion: "Version"
        case .ctcpPing: "Ping"
        case .ctcpTime: "Time"
        case .op: "Op"
        case .deop: "Deop"
        case .voice: "Voice"
        case .devoice: "Devoice"
        case .kick: "Kick"
        case .ban: "Ban"
        case .kickban: "Kick + Ban"
        case .ignore: "Ignore"
        case .unignore: "Unignore"
        }
    }

    /// Needs channel operator status.
    var needsOp: Bool {
        switch self {
        case .op, .deop, .voice, .devoice, .kick, .ban, .kickban: true
        default: false
        }
    }
}

/// Channel members, operators first. Uses an AppKit table so channels with
/// thousands of members (e.g. #linux) only create rows for what's on screen.
struct MemberListView: View, Equatable {
    let members: [ChatMember]
    /// `ChatBuffer.membersVersion`: the list is only redrawn when it changes.
    let version: Int
    /// Which channel this is (the table scrolls to the top when it changes).
    let bufferKey: BufferRef
    /// We are a channel operator here (enables Op/Kick/Ban…).
    let canModerate: Bool
    /// Our nickname (shown in our own colour).
    let ownNickname: String
    /// Theme colours, so nicknames match the messages.
    let style: RenderStyle
    let onAction: (MemberAction, String) -> Void
    var isIgnored: ((String) -> Bool)? = nil

    nonisolated static func == (lhs: MemberListView, rhs: MemberListView) -> Bool {
        MainActor.assumeIsolated {
            lhs.version == rhs.version
                && lhs.bufferKey == rhs.bufferKey
                && lhs.members.count == rhs.members.count
                && lhs.canModerate == rhs.canModerate
                && lhs.ownNickname == rhs.ownNickname
                && lhs.style.version == rhs.style.version
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(members.count.formatted()) \(members.count == 1 ? "member" : "members")")
                .font(.headline)
                .foregroundStyle(Color(nsColor: style.events))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            Divider()
            MemberTableView(
                members: members,
                version: version,
                bufferKey: bufferKey,
                canModerate: canModerate,
                ownNickname: ownNickname,
                style: style,
                onAction: onAction,
                isIgnored: isIgnored
            )
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .background(style.background.map { Color(nsColor: $0) } ?? .clear)
    }
}

private struct MemberTableView: NSViewRepresentable {
    let members: [ChatMember]
    let version: Int
    let bufferKey: BufferRef
    let canModerate: Bool
    let ownNickname: String
    let style: RenderStyle
    let onAction: (MemberAction, String) -> Void
    var isIgnored: ((String) -> Bool)? = nil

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
        column.minWidth = 40
        table.dataSource = context.coordinator
        table.delegate = context.coordinator
        table.target = context.coordinator
        table.doubleAction = #selector(Coordinator.doubleClicked(_:))
        let menu = NSMenu()
        menu.delegate = context.coordinator
        table.menu = menu

        let scrollView = NSScrollView()
        scrollView.documentView = table
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false

        context.coordinator.table = table
        context.coordinator.onAction = onAction
        context.coordinator.isIgnored = isIgnored
        context.coordinator.canModerate = canModerate
        context.coordinator.apply(members, version: version, key: bufferKey, style: style, ownNickname: ownNickname)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.onAction = onAction
        context.coordinator.isIgnored = isIgnored
        context.coordinator.canModerate = canModerate
        context.coordinator.apply(members, version: version, key: bufferKey, style: style, ownNickname: ownNickname)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    /// Take whatever width the panel gives us. Without this, SwiftUI asks the
    /// table how wide it wants to be (the longest nickname) and the member
    /// panel resizes itself on every channel switch, ignoring the user's width.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSScrollView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 200, height: proposal.height ?? 400)
    }

    @MainActor
    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate {
        weak var table: NSTableView?
        var onAction: ((MemberAction, String) -> Void)?
        /// Asked when the menu opens, to offer Ignore or Unignore.
        var isIgnored: ((String) -> Bool)?
        var canModerate = false
        private var menuNick: String?
        private var members: [ChatMember] = []
        private var version = -1
        private var key: BufferRef?
        private static let cellID = NSUserInterfaceItemIdentifier("memberCell")

        private var style: RenderStyle = .placeholder
        private var ownNickname = ""

        func apply(_ members: [ChatMember], version: Int, key: BufferRef, style: RenderStyle, ownNickname: String) {
            let styleChanged = style.version != self.style.version || ownNickname != self.ownNickname
            guard styleChanged || version != self.version || key != self.key || members.count != self.members.count else { return }
            let channelChanged = key != self.key
            self.style = style
            self.ownNickname = ownNickname
            if let table {
                let background = style.background ?? .clear
                table.backgroundColor = background
                table.enclosingScrollView?.drawsBackground = style.background != nil
                table.enclosingScrollView?.backgroundColor = background
            }
            self.members = members
            self.version = version
            self.key = key
            table?.reloadData()
            table?.sizeLastColumnToFit()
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
                    .foregroundColor: style.events,
                ]
            )
            // Same colour as the nickname in the messages (theme palette,
            // "Colour nicknames" setting, own colour for yourself).
            let isSelf = IRCCase.fold(member.nick) == IRCCase.fold(ownNickname)
            // Away people are dimmed, with a tooltip.
            let colour = style.nickColor(member.nick, isSelf: isSelf)
            text.append(NSAttributedString(string: member.nick, attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
                .foregroundColor: member.isAway ? colour.withAlphaComponent(0.45) : colour,
            ]))
            cell.textField?.attributedStringValue = text
            cell.toolTip = member.isAway ? "\(member.nick) is away" : member.nick
            return cell
        }

        // MARK: Double-click and right-click

        @objc func doubleClicked(_ sender: NSTableView) {
            let row = sender.clickedRow
            guard row >= 0, row < members.count else { return }
            onAction?(.query, members[row].nick)
        }

        func menuNeedsUpdate(_ menu: NSMenu) {
            menu.removeAllItems()
            guard let table, table.clickedRow >= 0, table.clickedRow < members.count else {
                menuNick = nil
                return
            }
            let nick = members[table.clickedRow].nick
            menuNick = nick
            let title = NSMenuItem(title: nick, action: nil, keyEquivalent: "")
            title.isEnabled = false
            menu.addItem(title)
            menu.addItem(.separator())
            for action in [MemberAction.query, .whois, .copy, .insert] {
                menu.addItem(item(for: action))
            }
            let ctcp = NSMenuItem(title: "CTCP", action: nil, keyEquivalent: "")
            let ctcpMenu = NSMenu()
            for action in [MemberAction.ctcpVersion, .ctcpPing, .ctcpTime] {
                ctcpMenu.addItem(item(for: action))
            }
            ctcp.submenu = ctcpMenu
            menu.addItem(ctcp)
            menu.addItem(item(for: isIgnored?(nick) == true ? .unignore : .ignore))
            menu.addItem(.separator())
            for action in [MemberAction.op, .deop, .voice, .devoice] {
                menu.addItem(item(for: action))
            }
            menu.addItem(.separator())
            for action in [MemberAction.kick, .ban, .kickban] {
                menu.addItem(item(for: action))
            }
        }

        private func item(for action: MemberAction) -> NSMenuItem {
            let item = NSMenuItem(title: action.title, action: #selector(menuItemChosen(_:)), keyEquivalent: "")
            item.target = self
            item.tag = action.rawValue
            if action.needsOp && !canModerate {
                item.action = nil // shown greyed out: you need to be a channel operator
            }
            return item
        }

        @objc func menuItemChosen(_ sender: NSMenuItem) {
            guard let nick = menuNick, let action = MemberAction(rawValue: sender.tag) else { return }
            onAction?(action, nick)
        }

        private func makeCell() -> NSTableCellView {
            let cell = NSTableCellView()
            cell.identifier = Self.cellID
            let label = NSTextField(labelWithString: "")
            label.lineBreakMode = .byTruncatingTail
            label.translatesAutoresizingMaskIntoConstraints = false
            // A nickname longer than the panel is cut off with "…" (full name
            // in the tooltip) instead of pushing the label out of place.
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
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
